import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: paletteRoot
    anchors.fill: parent
    z: 120
    visible: isOpen
    enabled: isOpen

    property bool isOpen: false
    property var musicLoader: null
    property var currentTheme: null
    property var rootWindow: null
    property var playlistWindow: null
    property var equalizerWindow: null
    property Item backdropSource: null

    property int selectedIndex: 0
    property var filteredItems: []

    readonly property bool isLight: Boolean(currentTheme && currentTheme.isLight)
    readonly property color accentColor: (currentTheme && currentTheme.accent) ? currentTheme.accent : "#38bdf8"
    readonly property color fgPrimary: isLight ? "#0F172A" : "#f8fafc"
    readonly property color fgMuted: isLight ? "#475569" : "#94a3b8"
    readonly property color rowFill: isLight ? "#88E2DDD3" : "#18141E30"
    readonly property color rowHoverFill: isLight ? "#B8D6D0C4" : "#22FFFFFF"
    readonly property color rowBorderCol: isLight ? "#240F172A" : "#243248"

    signal closed()

    function open() {
        searchBox.text = ""
        selectedIndex = 0
        rebuildResults()
        isOpen = true
        searchBox.forceActiveFocus()
    }

    function close() {
        if (!isOpen) return
        isOpen = false
        closed()
    }

    function toggle() {
        if (isOpen) close()
        else open()
    }

    function rebuildResults() {
        var q = searchBox.text.trim().toLowerCase()
        var out = []

        var commands = [
            { kind: "cmd", icon: "sparkles", title: "Vibe: Deep Focus", subtitle: "Vocal EQ • Rain & Cafe Ambience • Start 25m Pomodoro", cmdId: "vibe_0", tags: "vibe focus study rain pomodoro" },
            { kind: "cmd", icon: "vinyl", title: "Vibe: Late Night", subtitle: "Vintage Amber • 12AX7 Tube • Rain & Fireplace", cmdId: "vibe_1", tags: "vibe night warm tube fire chill" },
            { kind: "cmd", icon: "lyrics", title: "Vibe: Karaoke Party", subtitle: "Sport Carbon • Vocal Cut -85% • Open Live Lyrics", cmdId: "vibe_2", tags: "vibe karaoke party sing lyrics" },
            { kind: "cmd", icon: "spectrum", title: "Vibe: Audiophile Pure", subtitle: "Flat EQ • Bypass Coloring • Bit-Clean Pass-Through", cmdId: "vibe_3", tags: "vibe audiophile pure direct bit clean flat" },
            { kind: "cmd", icon: "sparkles", title: "Toggle Smart AutoMix (AI DJ Transition)", subtitle: "Beat-phase sync, Camelot harmonic matching & DJ Bass-Swap", cmdId: "automix_toggle", tags: "automix crossfade dj harmonic camelot bpm mix" },
            { kind: "cmd", icon: "sparkles", title: "Sort Queue: Harmonic Camelot Flow", subtitle: "Order playlist by Camelot key & tempo transitions from current song", cmdId: "harmonic_flow", tags: "harmonic flow camelot dj setlist sort bpm key" },
            { kind: "cmd", icon: "sparkles", title: "AI Studio: Master Current Track", subtitle: "Run EBU R128 (-14 LUFS), ID3v2.3 & AutoMix MIR analysis in background", cmdId: "studio_master", tags: "ai studio master lufs replaygain automix ingest" },
            { kind: "cmd", icon: "eq", title: "Toggle WSOLA Pitch Keylock", subtitle: "Preserve musical key during pitch/tempo slider or AutoMix warp", cmdId: "keylock_toggle", tags: "keylock pitch wsola varispeed tempo sync" },
            { kind: "cmd", icon: "mic", title: "Karaoke 1 Chạm (Tách Lời Ca Sĩ)", subtitle: "Hạ giọng ca sĩ gốc 85% & mở lời chạy từng chữ", cmdId: "karaoke_sing", tags: "karaoke sing vocal cut hat" },
            { kind: "cmd", icon: "grid", title: "Mở Gallery Bìa Đĩa & Gu Nhạc", subtitle: "Lưới bìa đĩa lớn kèm thống kê Gu Nhạc Của Bạn", cmdId: "gallery_open", tags: "gallery album grid wrapped stats gu nhac" },
            { kind: "cmd", icon: "galaxy", title: "Mở Sonic Galaxy Constellation Map (X)", subtitle: "Bản đồ chòm sao âm thanh, Sonic Twins & vẽ Vibe Journey", cmdId: "galaxy_open", tags: "sonic galaxy map constellation star vibe journey camelot" },
            { kind: "cmd", icon: "scope", title: "Mở Phosphor Oscilloscope & Goniometer", subtitle: "Dao động ký PCM stereo & tương quan pha thực thời", cmdId: "eq_scope", tags: "scope oscilloscope goniometer phosphor lissajous phase" },
            { kind: "cmd", icon: "vinyl", title: "Deck: Direct-Drive Turntable (T)", subtitle: "Mâm đĩa than cổ điển kèm kim đọc & Strobe 180g", cmdId: "deck_vinyl", tags: "deck turntable vinyl platter" },
            { kind: "cmd", icon: "cassette", title: "Deck: Băng Cassette C-90 Smoked", subtitle: "Đầu băng từ Sony C-90 cuộn dây chuyển động thực", cmdId: "deck_cassette", tags: "deck cassette tape c90" },
            { kind: "cmd", icon: "vinyl", title: "Deck: 10.5\" Open-Reel Studer Studio", subtitle: "Máy băng cối NAB phòng thu kèm đồng hồ VU & 3 đầu từ", cmdId: "deck_open_reel", tags: "deck open reel studer nab studio tape" },
            { kind: "cmd", icon: "cover", title: "Stage: 3D Vinyl Sleeve Cover Art", subtitle: "Hiển thị bìa đĩa vuông độ phân giải cao", cmdId: "deck_cover", tags: "deck cover art sleeve" },
            { kind: "cmd", icon: "sun", title: "Chuyển nhanh Ban ngày / Ban đêm (Shift+D)", subtitle: "Đổi tức thì giữa Braun Daylight (Sáng) và chế độ tối", cmdId: "day_night", tags: "day night light dark sang toi braun obsidian" },
            { kind: "cmd", icon: "sparkles", title: "Âm thanh nguyên bản 100% (Bit-Exact Direct)", subtitle: "Tắt ngay 12AX7 Tube, EQ, Tape & phát trực tiếp không biến màu", cmdId: "vibe_3", tags: "bit exact direct pure goc khong re am thanh nguyen ban" },
            { kind: "cmd", icon: "sparkles", title: "Skin: Braun Daylight (Light Mode)", subtitle: "Giao diện sáng Dieter Rams tương phản cao ban ngày", cmdId: "skin_braun", tags: "theme skin braun light daylight" },
            { kind: "cmd", icon: "sparkles", title: "Skin: Cyber Neon OLED", subtitle: "Nền đen sâu Synthwave Violet / Cyan OLED", cmdId: "skin_neon", tags: "theme skin cyber neon oled dark" },
            { kind: "cmd", icon: "maximize", title: "Cinema: 360° Radial Halo Stage", subtitle: "Sân khấu đĩa than & hào quang xoay toàn màn", cmdId: "cinema_halo", tags: "cinema art mode halo 360 fullscreen" },
            { kind: "cmd", icon: "spectrum", title: "Cinema: Phosphor CRT Wave", subtitle: "Màn hình dao động ký CRT phòng thu cổ điển", cmdId: "cinema_crt", tags: "cinema art mode crt wave oscilloscope" },
            { kind: "cmd", icon: "info", title: "Cinema: Editorial Magazine Stage", subtitle: "Bố cục tạp chí nghệ thuật & lời karaoke nổi bật", cmdId: "cinema_editorial", tags: "cinema art mode editorial magazine" },
            { kind: "cmd", icon: "lyrics", title: "Cinema: Lụa Mờ / Minimal Silk", subtitle: "Ánh sáng lụa tĩnh lặng & lời karaoke tập trung", cmdId: "cinema_silk", tags: "cinema art mode silk lua minimal lyric focus" },
            { kind: "cmd", icon: "sparkles", title: "Cinema: Ferrofluid 3D GLSL", subtitle: "Sân khấu chất lỏng từ tính Ferrofluid 3D phản hồi bass", cmdId: "cinema_ferro", tags: "cinema art mode ferrofluid 3d glsl shader liquid" },
            { kind: "cmd", icon: "maximize", title: "Chế Độ Sân Khấu Toàn Màn Hình (F11)", subtitle: "Màn hình party đĩa than lớn, sóng Aurora & karaoke", cmdId: "cinema_mode", tags: "cinema party fullscreen f11 san khau" },
            { kind: "cmd", icon: "camera", title: "Tạo Thẻ Câu Hát (Lyric Poster)", subtitle: "Xuất poster câu lyric copy Zalo/Messenger hoặc lưu PNG", cmdId: "lyric_poster", tags: "poster share card lyric anh chup" },
            { kind: "cmd", icon: "help", title: "Hướng Dẫn Nhanh 4 Bước (?)", subtitle: "Khám phá nhanh các tính năng nổi bật trong 30 giây", cmdId: "quick_tour", tags: "help tour huong dan" },
            { kind: "cmd", icon: "bolt", title: "Mood: Sôi Động / Electronic", subtitle: "Bass sâu chắc, bật Dynamic Art & chuẩn hóa -14 LUFS", cmdId: "mood_upbeat", tags: "mood soi dong electronic party" },
            { kind: "cmd", icon: "popout", title: "Toggle Floating Mini Dock (D)", subtitle: "Always-on-Top Dynamic Island bar with live lyric", cmdId: "mini_dock", tags: "mini dock window float top island" },
            { kind: "cmd", icon: "lyrics", title: "Toggle Floating Desktop Lyrics (G)", subtitle: "Always-on-Top word-synced karaoke strip over any app", cmdId: "desktop_lyrics", tags: "desktop lyrics float bar karaoke overlay" },
            { kind: "cmd", icon: "pin", title: "Toggle Lyrics Click-Through Lock", subtitle: "Let mouse clicks pass through Desktop Lyrics Bar", cmdId: "desktop_lyrics_lock", tags: "lock click through transparent pin lyrics" },
            { kind: "cmd", icon: "lyrics", title: "Toggle Live Lyrics Stage (L)", subtitle: "Full cockpit stage with synced scrolling lyrics", cmdId: "lyrics", tags: "lyrics stage lrc karaoke" },
            { kind: "cmd", icon: "repeat", title: "Step A-B Loop (B)", subtitle: "Mark Point A -> Point B -> Clear active loop", cmdId: "ab_loop", tags: "ab loop repeat solo chorus" },
            { kind: "cmd", icon: "clock", title: "Toggle Focus Pomodoro (25/5)", subtitle: "Start or stop 25m deep work / 5m break cycle", cmdId: "pomo", tags: "pomodoro focus timer work break" },
            { kind: "cmd", icon: "rain", title: "Open Ambient Mixer & Signal Path", subtitle: "Mix Rain / Cafe / Fireplace & inspect audio chain", cmdId: "eq_ambient", tags: "ambient rain cafe fire signal path mixer" },
            { kind: "cmd", icon: "eq", title: "Open Studio Equalizer & VU (E)", subtitle: "5-Band Parametric EQ, 32-Band FFT & McIntosh VU", cmdId: "eq_open", tags: "equalizer eq fft vu spectrum" },
            { kind: "cmd", icon: "queue", title: "Open Playlist & Up Next Queue (P)", subtitle: "Browse All, Up Next Queue, Albums, Artists, Genres", cmdId: "pl_queue", tags: "playlist queue albums artists genres" },
            { kind: "cmd", icon: "volumeHigh", title: "EQ Preset: Bass Boost", subtitle: "Punchy sub-bass studio curve", cmdId: "eq_1", tags: "eq preset bass boost" },
            { kind: "cmd", icon: "clock", title: "Sleep Timer: 30 Minutes", subtitle: "Fade out cleanly after 30 minutes", cmdId: "sleep_30", tags: "sleep timer 30" },
            { kind: "cmd", icon: "clock", title: "Sleep Timer: Off", subtitle: "Cancel active sleep countdown", cmdId: "sleep_0", tags: "sleep timer off cancel" }
        ]

        for (var i = 0; i < commands.length; ++i) {
            var c = commands[i]
            if (q === "" ||
                c.title.toLowerCase().indexOf(q) >= 0 ||
                c.subtitle.toLowerCase().indexOf(q) >= 0 ||
                c.tags.indexOf(q) >= 0) {
                out.push(c)
            }
        }

        if (musicLoader && musicLoader.playlist) {
            var files = musicLoader.playlist
            var addedTracks = 0
            var maxTracks = (q === "") ? 8 : 24
            for (var j = 0; j < files.length && addedTracks < maxTracks; ++j) {
                var f = files[j]
                if (q === "" || musicLoader.matchesSearch(f, q)) {
                    var t = musicLoader.getTitle(f)
                    var a = musicLoader.getArtist(f)
                    var al = musicLoader.getAlbum(f)
                    out.push({
                        kind: "track",
                        icon: (j === musicLoader.currentIndex) ? "play" : "music",
                        title: t,
                        subtitle: a + ((al && al !== "-") ? (" • " + al) : ""),
                        trackIndex: j
                    })
                    addedTracks++
                }
            }
        }

        filteredItems = out
        if (selectedIndex >= filteredItems.length) {
            selectedIndex = Math.max(0, filteredItems.length - 1)
        }
    }

    function executeItem(item) {
        if (!item) return
        if (item.kind === "track") {
            if (musicLoader) musicLoader.playAt(item.trackIndex)
            close()
            return
        }

        switch (item.cmdId) {
        case "vibe_0":
            if (musicLoader) musicLoader.applyVibeScene(0)
            break
        case "vibe_1":
            if (musicLoader) musicLoader.applyVibeScene(1)
            break
        case "vibe_2":
            if (musicLoader) musicLoader.applyVibeScene(2)
            if (rootWindow) {
                rootWindow.isGalleryStageActive = false
                rootWindow.isLyricsStageActive = true
            }
            break
        case "vibe_3":
            if (musicLoader) musicLoader.applyVibeScene(3)
            break
        case "automix_toggle":
            if (musicLoader) musicLoader.cycleAutoMixOrCrossfade()
            break
        case "harmonic_flow":
            if (musicLoader) musicLoader.sortPlaylistHarmonically(true)
            if (playlistWindow) {
                playlistWindow.activeTab = 0
                playlistWindow.open()
            }
            break
        case "studio_master":
            if (musicLoader) musicLoader.masterCurrentTrackInStudio()
            break
        case "keylock_toggle":
            if (musicLoader && musicLoader.dspEngine) {
                musicLoader.dspEngine.keylockEnabled = !musicLoader.dspEngine.keylockEnabled
            }
            break
        case "karaoke_sing":
            if (rootWindow) rootWindow.triggerKaraokeSing()
            break
        case "gallery_open":
            if (rootWindow) {
                rootWindow.isLyricsStageActive = false
                rootWindow.isGalaxyStageActive = false
                rootWindow.isGalleryStageActive = true
            }
            break
        case "galaxy_open":
            if (rootWindow) {
                rootWindow.isLyricsStageActive = false
                rootWindow.isGalleryStageActive = false
                rootWindow.isGalaxyStageActive = true
            }
            break
        case "eq_scope":
            if (equalizerWindow) {
                equalizerWindow.currentTab = 4
                equalizerWindow.open()
            }
            break
        case "deck_vinyl":
            if (rootWindow) rootWindow.selectDeckMode("vinyl")
            break
        case "deck_cassette":
            if (rootWindow) rootWindow.selectDeckMode("cassette")
            break
        case "deck_open_reel":
            if (rootWindow) rootWindow.selectDeckMode("open_reel")
            break
        case "deck_cover":
            if (rootWindow) rootWindow.selectDeckMode("cover")
            break
        case "skin_braun":
            if (musicLoader) musicLoader.setThemeIndex(4)
            break
        case "day_night":
            if (rootWindow) rootWindow.toggleDayNightTheme()
            break
        case "skin_neon":
            if (musicLoader) musicLoader.setThemeIndex(5)
            break
        case "cinema_halo":
            if (rootWindow) rootWindow.selectCinemaArtMode(0)
            break
        case "cinema_crt":
            if (rootWindow) rootWindow.selectCinemaArtMode(1)
            break
        case "cinema_editorial":
            if (rootWindow) rootWindow.selectCinemaArtMode(2)
            break
        case "cinema_silk":
            if (rootWindow) rootWindow.selectCinemaArtMode(3)
            break
        case "cinema_ferro":
            if (rootWindow) rootWindow.selectCinemaArtMode(4)
            break
        case "cinema_mode":
            if (rootWindow) rootWindow.toggleCinemaMode()
            break
        case "lyric_poster":
            if (rootWindow) rootWindow.openLyricPosterModal("", "")
            break
        case "quick_tour":
            if (rootWindow) rootWindow.openQuickTour()
            break
        case "mood_upbeat":
            if (musicLoader) musicLoader.applyVibeScene(4)
            break
        case "mini_dock":
            if (rootWindow) rootWindow.toggleMiniDock()
            break
        case "desktop_lyrics":
            if (rootWindow) rootWindow.toggleDesktopLyrics()
            break
        case "desktop_lyrics_lock":
            if (typeof trayController !== "undefined" && trayController) {
                trayController.setDesktopLyricsLocked(!trayController.desktopLyricsLocked)
            }
            break
        case "lyrics":
            if (rootWindow) {
                var nextLyrics = !rootWindow.isLyricsStageActive
                if (nextLyrics) rootWindow.isGalleryStageActive = false
                rootWindow.isLyricsStageActive = nextLyrics
            }
            break
        case "ab_loop":
            if (musicLoader) musicLoader.toggleAbLoopStep()
            break
        case "pomo":
            if (musicLoader) {
                if (musicLoader.pomodoroMode === 0) musicLoader.startPomodoro(25, 5)
                else musicLoader.stopPomodoro()
            }
            break
        case "eq_ambient":
            if (equalizerWindow) {
                equalizerWindow.currentTab = 3
                equalizerWindow.open()
            }
            break
        case "eq_open":
            if (equalizerWindow) equalizerWindow.open()
            break
        case "pl_queue":
            if (playlistWindow) {
                playlistWindow.activeTab = 1
                playlistWindow.open()
            }
            break
        case "eq_1":
            if (musicLoader && musicLoader.dspEngine) musicLoader.dspEngine.applyEqPreset(1)
            break
        case "sleep_30":
            if (musicLoader) musicLoader.setSleepTimer(30)
            break
        case "sleep_0":
            if (musicLoader) musicLoader.setSleepTimer(0)
            break
        }
        close()
    }

    // Backdrop dim scrim (click outside closes cleanly)
    Rectangle {
        anchors.fill: parent
        color: paletteRoot.isLight ? "#5C0F172A" : "#b004070e"

        MouseArea {
            anchors.fill: parent
            onClicked: paletteRoot.close()
        }
    }

    // Center Frosted Glass Modal Card
    Item {
        id: modalCard
        width: Math.min(parent.width - 32, 560)
        height: Math.min(parent.height - 32, 376)
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.max(16, (parent.height - height) * 0.28)

        FrostedSurface {
            anchors.fill: parent
            radius: 18
            tintColor: paletteRoot.isLight ? "#F6F3EC" : "#0B101D"
            tintOpacity: paletteRoot.isLight ? 0.96 : 0.94
            borderColor: Qt.alpha(paletteRoot.accentColor, 0.55)
            backdropSource: paletteRoot.backdropSource
        }

        // Absorb clicks inside modal
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 10

            // Top Command Input Bar
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 42
                radius: 12
                color: paletteRoot.isLight ? "#ECE7DC" : "#18141E30"
                border.color: searchBox.activeFocus ? paletteRoot.accentColor : (paletteRoot.isLight ? "#300F172A" : "#2AFFFFFF")
                border.width: 1.2

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 10
                    spacing: 8

                    AppIcon { name: "command"; size: 15; color: paletteRoot.accentColor }

                    TextInput {
                        id: searchBox
                        Layout.fillWidth: true
                        color: paletteRoot.fgPrimary
                        font.pixelSize: 13
                        selectByMouse: true
                        verticalAlignment: TextInput.AlignVCenter

                        Text {
                            visible: searchBox.text.length === 0
                            text: "Tìm bài hát, đổi Vibe Scene hoặc chạy lệnh nhanh..."
                            color: paletteRoot.fgMuted
                            font.pixelSize: 12
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        onTextChanged: {
                            paletteRoot.selectedIndex = 0
                            paletteRoot.rebuildResults()
                        }

                        Keys.onDownPressed: {
                            if (paletteRoot.filteredItems.length > 0) {
                                paletteRoot.selectedIndex = Math.min(paletteRoot.filteredItems.length - 1, paletteRoot.selectedIndex + 1)
                                resultsList.positionViewAtIndex(paletteRoot.selectedIndex, ListView.Contain)
                            }
                        }
                        Keys.onUpPressed: {
                            if (paletteRoot.filteredItems.length > 0) {
                                paletteRoot.selectedIndex = Math.max(0, paletteRoot.selectedIndex - 1)
                                resultsList.positionViewAtIndex(paletteRoot.selectedIndex, ListView.Contain)
                            }
                        }
                        Keys.onReturnPressed: {
                            if (paletteRoot.selectedIndex >= 0 && paletteRoot.selectedIndex < paletteRoot.filteredItems.length) {
                                paletteRoot.executeItem(paletteRoot.filteredItems[paletteRoot.selectedIndex])
                            }
                        }
                        Keys.onEnterPressed: {
                            if (paletteRoot.selectedIndex >= 0 && paletteRoot.selectedIndex < paletteRoot.filteredItems.length) {
                                paletteRoot.executeItem(paletteRoot.filteredItems[paletteRoot.selectedIndex])
                            }
                        }
                        Keys.onEscapePressed: paletteRoot.close()
                    }

                    Rectangle {
                        Layout.preferredWidth: escTxt.implicitWidth + 12
                        Layout.preferredHeight: 22
                        radius: 6
                        color: paletteRoot.isLight ? "#DFD9CE" : "#1e293b"
                        border.color: paletteRoot.isLight ? "#300F172A" : "#334155"
                        Text {
                            id: escTxt
                            anchors.centerIn: parent
                            text: "ESC"
                            color: paletteRoot.fgMuted
                            font.pixelSize: 9
                            font.bold: true
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: paletteRoot.close()
                        }
                    }
                }
            }

            // Results Area (Empty State + ListView)
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                ColumnLayout {
                    anchors.centerIn: parent
                    visible: paletteRoot.filteredItems.length === 0
                    spacing: 8

                    AppIcon {
                        name: "search"
                        size: 32
                        color: paletteRoot.fgMuted
                        Layout.alignment: Qt.AlignHCenter
                    }
                    Text {
                        text: "Không có kết quả cho \"" + searchBox.text.trim() + "\""
                        color: paletteRoot.fgPrimary
                        font.family: "Segoe UI"
                        font.pixelSize: 13
                        font.bold: true
                        Layout.alignment: Qt.AlignHCenter
                    }
                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredHeight: 28
                        Layout.preferredWidth: palClearTxt.implicitWidth + 24
                        radius: 14
                        color: palClearMa.containsMouse ? paletteRoot.accentColor : paletteRoot.rowFill
                        border.color: palClearMa.containsMouse ? paletteRoot.accentColor : paletteRoot.rowBorderCol
                        border.width: 1
                        Text {
                            id: palClearTxt
                            anchors.centerIn: parent
                            text: "Xóa bộ lọc"
                            color: palClearMa.containsMouse ? (paletteRoot.isLight ? "#FFFFFF" : "#060911") : paletteRoot.fgPrimary
                            font.family: "Segoe UI"
                            font.pixelSize: 11
                            font.bold: true
                        }
                        MouseArea {
                            id: palClearMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                searchBox.text = ""
                                searchBox.forceActiveFocus()
                            }
                        }
                    }
                }

                // Results List
                ListView {
                    id: resultsList
                    anchors.fill: parent
                    visible: paletteRoot.filteredItems.length > 0
                    clip: true
                    spacing: 4
                    model: paletteRoot.filteredItems

                delegate: Rectangle {
                    id: paletteDelegate
                    required property var modelData
                    required property int index
                    width: resultsList.width
                    height: 46
                    radius: 10
                    readonly property bool isSel: index === paletteRoot.selectedIndex || rowHover.containsMouse
                    color: (index === paletteRoot.selectedIndex)
                           ? Qt.rgba(paletteRoot.accentColor.r, paletteRoot.accentColor.g, paletteRoot.accentColor.b, paletteRoot.isLight ? 0.16 : 0.22)
                           : (rowHover.containsMouse ? paletteRoot.rowHoverFill : paletteRoot.rowFill)
                    border.color: (index === paletteRoot.selectedIndex) ? paletteRoot.accentColor : paletteRoot.rowBorderCol
                    border.width: 1

                    MouseArea {
                        id: rowHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: paletteRoot.selectedIndex = index
                        onClicked: paletteRoot.executeItem(modelData)
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 10

                        Rectangle {
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 28
                            radius: 8
                            color: (index === paletteRoot.selectedIndex)
                                   ? Qt.rgba(paletteRoot.accentColor.r, paletteRoot.accentColor.g, paletteRoot.accentColor.b, 0.20)
                                   : (paletteRoot.isLight ? "#180F172A" : "#14FFFFFF")
                            AppIcon {
                                anchors.centerIn: parent
                                visible: (paletteDelegate.y - resultsList.contentY >= -2) && (paletteDelegate.y + paletteDelegate.height - resultsList.contentY <= resultsList.height + 2)
                                name: modelData.icon || "sparkles"
                                size: 14
                                color: (index === paletteRoot.selectedIndex) ? paletteRoot.accentColor : (paletteRoot.isLight ? "#334155" : "#CBD5E1")
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                text: modelData.title
                                color: paletteRoot.fgPrimary
                                font.pixelSize: 12
                                font.bold: true
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                            Text {
                                text: modelData.subtitle
                                color: paletteRoot.fgMuted
                                font.pixelSize: 10
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }

                        // Optional Play Next pill on Track entries
                        Rectangle {
                            visible: modelData.kind === "track"
                            Layout.preferredHeight: 22
                            Layout.preferredWidth: nextTxt.implicitWidth + 12
                            radius: 7
                            color: nextBtnArea.containsMouse ? paletteRoot.accentColor : (paletteRoot.isLight ? "#DFD9CE" : "#1e293b")
                            border.color: paletteRoot.isLight ? "#300F172A" : "#334155"
                            Text {
                                id: nextTxt
                                anchors.centerIn: parent
                                text: "+ Next"
                                color: nextBtnArea.containsMouse ? (paletteRoot.isLight ? "#FFFFFF" : "#080a0f") : (paletteRoot.isLight ? "#1E293B" : "#cbd5e1")
                                font.pixelSize: 10
                                font.bold: true
                            }
                            MouseArea {
                                id: nextBtnArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (paletteRoot.musicLoader) {
                                        paletteRoot.musicLoader.playNext(modelData.trackIndex)
                                    }
                                    paletteRoot.close()
                                }
                            }
                        }

                        Text {
                            visible: modelData.kind === "cmd"
                            text: "RUN"
                            color: (index === paletteRoot.selectedIndex) ? paletteRoot.accentColor : paletteRoot.fgMuted
                            font.family: "Cascadia Mono"
                            font.pixelSize: 10
                            font.bold: true
                        }
                    }
                }
            }
            }
        }
    }
}
