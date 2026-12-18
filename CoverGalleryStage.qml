import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import CustomImage 1.0

Rectangle {
    id: galleryRoot

    property var musicLoader: null
    property var currentTheme: null
    property string activeFilter: "all" // "all" | "upbeat" | "chill" | "fav"
    property string searchQuery: ""
    property var galleryModel: []
    property var statsData: ({})
    property bool _loadedOnce: false
    property real _settledGridW: 640
    property bool _settledGridOnce: false
    property bool coverFlowMode: false
    property int flowIndex: 0
    property real smoothFlowPos: flowIndex
    Behavior on smoothFlowPos { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
    readonly property bool isScrolled: !coverFlowMode && albumGrid.contentY > 68

    Timer {
        id: galleryResizeTimer
        interval: 65
        repeat: false
        onTriggered: {
            if (albumGrid.width > 40) {
                galleryRoot._settledGridW = albumGrid.width
                galleryRoot._settledGridOnce = true
            }
        }
    }

    signal requestClose()
    signal requestOpenTour()

    readonly property color accentCol: currentTheme ? currentTheme.accent : "#38bdf8"
    readonly property color cardBgCol: currentTheme ? currentTheme.cardBg : "#45161f30"
    readonly property bool isLight: Boolean(currentTheme && currentTheme.isLight)
    readonly property color accentOnText: ((0.299 * accentCol.r + 0.587 * accentCol.g + 0.114 * accentCol.b) > 0.54) ? "#060911" : "#FFFFFF"
    readonly property color brightAccent: isLight ? accentCol : Qt.lighter(accentCol, 1.58)
    readonly property color fgPrimary: isLight ? "#0F172A" : "#F8FAFC"
    readonly property color fgSecondary: isLight ? "#475569" : "#94A3B8"
    readonly property color fgMuted: isLight ? "#64748B" : "#CBD5E1"
    readonly property color cardFill: isLight ? "#DCE6E1D6" : "#120F172A"
    readonly property color cardHover: isLight ? "#EDEAE0D2" : "#20FFFFFF"
    readonly property color pillFill: isLight ? "#140F172A" : "#12FFFFFF"
    readonly property color pillHover: isLight ? "#220F172A" : "#24FFFFFF"
    readonly property color pillBorder: isLight ? "#280F172A" : "#24FFFFFF"

    radius: 20
    color: isLight ? "#ECF4F1EA" : (currentTheme ? Qt.rgba(galleryRoot.cardBgCol.r, galleryRoot.cardBgCol.g, galleryRoot.cardBgCol.b, 0.62) : "#960A0D14")
    border.color: currentTheme ? currentTheme.cardBorder : "#25ffffff"
    border.width: 1

    function refreshGallery() {
        if (!musicLoader) {
            galleryModel = []
            statsData = {}
            return
        }
        galleryModel = musicLoader.getGalleryTracks(activeFilter, searchQuery)
        statsData = musicLoader.listeningStats
        if (galleryModel.length > 0) {
            var curIdx = musicLoader.currentIndex
            var foundPos = 0
            for (var k = 0; k < galleryModel.length; ++k) {
                if (galleryModel[k].index === curIdx) {
                    foundPos = k
                    break
                }
            }
            flowIndex = Math.max(0, Math.min(galleryModel.length - 1, foundPos))
        } else {
            flowIndex = 0
        }
        _loadedOnce = true
    }

    CustomImage {
        id: emptyGalleryArtHolder
        visible: false
        width: 0
        height: 0
    }

    onVisibleChanged: {
        if (visible) {
            if (albumGrid.width > 40) {
                _settledGridW = albumGrid.width
                _settledGridOnce = true
            }
            refreshGallery()
        }
    }
    Component.onCompleted: if (visible) refreshGallery()

    Connections {
        target: galleryRoot.musicLoader ? galleryRoot.musicLoader : null
        function onPlaylistChanged() { if (galleryRoot.visible) galleryRoot.refreshGallery() }
        function onCurrentSongChanged() { if (galleryRoot.visible) galleryRoot.refreshGallery() }
        function onFavoriteChanged() { if (galleryRoot.visible) galleryRoot.refreshGallery() }
        function onListeningStatsChanged() { if (galleryRoot.visible) galleryRoot.refreshGallery() }
    }

    // Subtle top accent highlight rim
    Rectangle {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 24
        anchors.rightMargin: 24
        height: 2
        radius: 1
        color: galleryRoot.accentCol
        opacity: 0.55
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 18
        spacing: 10

        // 1. Sticky Filter Strip + Revealable Spotify Play Circle + Instant Search + Random Play
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            // Spotify Sticky Play Button (appears automatically once scrolled past stats hero)
            Rectangle {
                id: galStickyPlayBtn
                Layout.preferredHeight: 34
                Layout.preferredWidth: galleryRoot.isScrolled ? 34 : 0
                radius: 17
                visible: Layout.preferredWidth > 2
                clip: true
                color: galleryRoot.accentCol
                scale: galStickyPlayMa.pressed ? 0.92 : (galStickyPlayMa.containsMouse ? 1.06 : 1.0)
                opacity: galleryRoot.isScrolled ? 1.0 : 0.0
                Behavior on Layout.preferredWidth { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 150 } }
                Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutQuad } }

                AppIcon {
                    anchors.centerIn: parent
                    anchors.horizontalCenterOffset: (galleryRoot.musicLoader && galleryRoot.musicLoader.deckActive) ? 0 : 1
                    name: (galleryRoot.musicLoader && galleryRoot.musicLoader.deckActive) ? "pause" : "play"
                    size: 14
                    color: galleryRoot.isLight ? "#FFFFFF" : "#060911"
                }

                MouseArea {
                    id: galStickyPlayMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (!galleryRoot.musicLoader) return
                        if (galleryRoot.musicLoader.deckActive) galleryRoot.musicLoader.playPauseToggle()
                        else if (galleryRoot.galleryModel.length > 0) galleryRoot.musicLoader.playAt(galleryRoot.galleryModel[0].index)
                        else galleryRoot.musicLoader.playPauseToggle()
                    }
                }
            }

            Repeater {
                model: [
                    { key: "all", icon: "grid", label: "Tất cả" },
                    { key: "upbeat", icon: "bolt", label: "Sôi động" },
                    { key: "chill", icon: "rain", label: "Chill đêm" },
                    { key: "fav", icon: "heartFilled", label: "Yêu thích" }
                ]
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool active: galleryRoot.activeFilter === modelData.key
                    Layout.preferredHeight: 32
                    Layout.preferredWidth: fltRow.implicitWidth + 18
                    Layout.minimumWidth: fltRow.implicitWidth + 18
                    radius: 16
                    color: active
                           ? galleryRoot.accentCol
                           : (fltMa.containsMouse ? galleryRoot.pillHover : galleryRoot.pillFill)
                    border.color: active ? galleryRoot.accentCol : galleryRoot.pillBorder
                    border.width: 1

                    RowLayout {
                        id: fltRow
                        anchors.centerIn: parent
                        spacing: 5
                        AppIcon {
                            name: modelData.icon
                            size: 12
                            color: parent.parent.active ? (galleryRoot.isLight ? "#FFFFFF" : "#060911") : galleryRoot.fgSecondary
                        }
                        Text {
                            text: modelData.label
                            color: parent.parent.active ? (galleryRoot.isLight ? "#FFFFFF" : "#060911") : galleryRoot.fgPrimary
                            font.family: "Segoe UI"
                            font.pixelSize: 11
                            font.bold: true
                        }
                    }
                    MouseArea {
                        id: fltMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            galleryRoot.activeFilter = modelData.key
                            galleryRoot.refreshGallery()
                        }
                    }
                }
            }

            // Quick Search Input with 1-Click Clear
            Rectangle {
                Layout.fillWidth: true
                Layout.minimumWidth: 140
                Layout.preferredHeight: 32
                radius: 16
                color: galleryRoot.cardFill
                border.color: galSearchField.activeFocus ? galleryRoot.accentCol : galleryRoot.pillBorder
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 8
                    spacing: 6
                    AppIcon { name: "search"; size: 13; color: galSearchField.text.length > 0 ? galleryRoot.accentCol : galleryRoot.fgSecondary }
                    TextInput {
                        id: galSearchField
                        Layout.fillWidth: true
                        color: galleryRoot.fgPrimary
                        font.family: "Segoe UI"
                        font.pixelSize: 11
                        clip: true
                        selectByMouse: true
                        onTextChanged: {
                            galleryRoot.searchQuery = text
                            galleryRoot.refreshGallery()
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Tìm tên bài hát, ca sĩ, thể loại..."
                            color: galleryRoot.fgSecondary
                            font.family: "Segoe UI"
                            font.pixelSize: 11
                            visible: galSearchField.text.length === 0
                        }
                    }
                    Rectangle {
                        visible: galSearchField.text.length > 0
                        Layout.preferredWidth: 18
                        Layout.preferredHeight: 18
                        radius: 9
                        color: galClearMa.containsMouse ? galleryRoot.pillHover : galleryRoot.pillFill
                        AppIcon { anchors.centerIn: parent; name: "close"; size: 9; color: galleryRoot.fgPrimary }
                        MouseArea {
                            id: galClearMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                galSearchField.text = ""
                                galSearchField.forceActiveFocus()
                            }
                        }
                    }
                }
            }

            // 3D Cover Flow <-> Grid Wall View Switcher Pill
            Rectangle {
                Layout.preferredHeight: 32
                Layout.preferredWidth: flowToggleRow.implicitWidth + 18
                Layout.minimumWidth: flowToggleRow.implicitWidth + 18
                radius: 16
                color: galleryRoot.coverFlowMode
                       ? galleryRoot.accentCol
                       : (flowToggleMa.containsMouse ? galleryRoot.pillHover : galleryRoot.pillFill)
                border.color: galleryRoot.coverFlowMode ? galleryRoot.accentCol : galleryRoot.pillBorder
                border.width: 1
                RowLayout {
                    id: flowToggleRow
                    anchors.centerIn: parent
                    spacing: 5
                    AppIcon {
                        name: galleryRoot.coverFlowMode ? "cover" : "grid"
                        size: 12
                        color: galleryRoot.coverFlowMode ? (galleryRoot.isLight ? "#FFFFFF" : "#060911") : galleryRoot.brightAccent
                    }
                    Text {
                        text: galleryRoot.coverFlowMode ? "3D Flow" : "Lưới / 3D"
                        color: galleryRoot.coverFlowMode ? galleryRoot.accentOnText : galleryRoot.fgPrimary
                        font.family: "Segoe UI"
                        font.pixelSize: 11
                        font.bold: true
                    }
                }
                MouseArea {
                    id: flowToggleMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: galleryRoot.coverFlowMode = !galleryRoot.coverFlowMode
                }
            }

            // Surprise Random Play Button
            Rectangle {
                Layout.preferredHeight: 32
                Layout.preferredWidth: randRow.implicitWidth + 18
                Layout.minimumWidth: randRow.implicitWidth + 18
                radius: 16
                color: randMa.containsMouse ? Qt.rgba(galleryRoot.accentCol.r, galleryRoot.accentCol.g, galleryRoot.accentCol.b, 0.25) : galleryRoot.pillFill
                border.color: galleryRoot.accentCol
                border.width: 1
                RowLayout {
                    id: randRow
                    anchors.centerIn: parent
                    spacing: 5
                    AppIcon { name: "shuffle"; size: 12; color: galleryRoot.brightAccent }
                    Text {
                        text: "Nghe ngẫu nhiên"
                        visible: galleryRoot._settledGridW >= 780
                        color: galleryRoot.fgPrimary
                        font.family: "Segoe UI"
                        font.pixelSize: 11
                        font.bold: true
                    }
                }
                MouseArea {
                    id: randMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (galleryRoot.galleryModel.length > 0 && galleryRoot.musicLoader) {
                            var pick = Math.floor(Math.random() * galleryRoot.galleryModel.length)
                            galleryRoot.musicLoader.playAt(galleryRoot.galleryModel[pick].index)
                        }
                    }
                }
            }
        }

        // Sticky Header Hairline when scrolled
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: galleryRoot.pillBorder
            opacity: galleryRoot.isScrolled ? 0.9 : 0.0
            Behavior on opacity { NumberAnimation { duration: 140 } }
        }

        // Empty State when Search / Filter yields 0 tracks
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: galleryRoot.galleryModel.length === 0

            ColumnLayout {
                anchors.centerIn: parent
                spacing: 10

                AppIcon {
                    name: "search"
                    size: 40
                    color: galleryRoot.fgSecondary
                    Layout.alignment: Qt.AlignHCenter
                }

                Text {
                    text: "Không có bài hát nào khớp bộ lọc"
                    color: galleryRoot.fgPrimary
                    font.family: "Segoe UI"
                    font.pixelSize: 15
                    font.bold: true
                    Layout.alignment: Qt.AlignHCenter
                }

                Text {
                    text: galSearchField.text.trim().length > 0
                          ? ("Không tìm thấy bìa đĩa phù hợp với \"" + galSearchField.text.trim() + "\".")
                          : "Danh mục đang chọn chưa có bài hát nào."
                    color: galleryRoot.fgSecondary
                    font.family: "Segoe UI"
                    font.pixelSize: 11
                    Layout.alignment: Qt.AlignHCenter
                    horizontalAlignment: Text.AlignHCenter
                }

                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 4
                    Layout.preferredHeight: 30
                    Layout.preferredWidth: galClearAllTxt.implicitWidth + 28
                    radius: 15
                    color: galClearAllMa.containsMouse ? galleryRoot.accentCol : galleryRoot.pillFill
                    border.color: galClearAllMa.containsMouse ? galleryRoot.accentCol : galleryRoot.pillBorder
                    border.width: 1

                    Text {
                        id: galClearAllTxt
                        anchors.centerIn: parent
                        text: "Xóa bộ lọc"
                        color: galClearAllMa.containsMouse ? galleryRoot.accentOnText : galleryRoot.fgPrimary
                        font.family: "Segoe UI"
                        font.pixelSize: 11
                        font.bold: true
                    }

                    MouseArea {
                        id: galClearAllMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            galSearchField.text = ""
                            galleryRoot.activeFilter = "all"
                            galleryRoot.refreshGallery()
                        }
                    }
                }
            }
        }

        // 2A. 3D Cover Flow Stage (Lazy-loaded Windowed 7-Slot Perspective Carousel + Mirror Floor Reflection)
        Loader {
            id: coverFlowLoader
            Layout.fillWidth: true
            Layout.fillHeight: true
            active: galleryRoot.coverFlowMode
            visible: galleryRoot.coverFlowMode && galleryRoot.galleryModel.length > 0
            sourceComponent: Component {
                Item {
                    id: coverFlowStage
                    clip: true

                    readonly property int totalCount: galleryRoot.galleryModel.length
                    readonly property int centerIdx: totalCount > 0 ? Math.max(0, Math.min(totalCount - 1, galleryRoot.flowIndex)) : 0
                    readonly property var centerItem: (totalCount > 0 && centerIdx < totalCount) ? galleryRoot.galleryModel[centerIdx] : null
                    readonly property real cardSpan: Math.max(168, Math.min(width * 0.30, height * 0.56))

                    // Ambient Spotlight Radial Pool Under Centered Album
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: parent.height * 0.44 - height * 0.42
                        width: coverFlowStage.cardSpan * 1.65
                        height: coverFlowStage.cardSpan * 1.45
                        radius: width * 0.5
                        color: Qt.rgba(galleryRoot.accentCol.r, galleryRoot.accentCol.g, galleryRoot.accentCol.b, galleryRoot.isLight ? 0.14 : 0.20)
                    }

                    // Smooth Mouse Wheel Navigation Across 3D Sleeves
                    WheelHandler {
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        onWheel: (wheel) => {
                            if (coverFlowStage.totalCount <= 0) return
                            var step = (wheel.angleDelta.y !== 0 ? -wheel.angleDelta.y : -wheel.angleDelta.x) > 0 ? 1 : -1
                            galleryRoot.flowIndex = Math.max(0, Math.min(coverFlowStage.totalCount - 1, galleryRoot.flowIndex + step))
                        }
                    }

                    // Windowed 7-Slot 3D Carousel (zero FBOs, instantaneous GPU transforms)
                    Repeater {
                        model: [-3, -2, -1, 0, 1, 2, 3]
                        delegate: Item {
                            id: flowSlot
                            required property int modelData
                            readonly property int itemIdx: Math.round(galleryRoot.smoothFlowPos) + modelData
                            readonly property bool validItem: itemIdx >= 0 && itemIdx < coverFlowStage.totalCount
                            readonly property var trackObj: validItem ? galleryRoot.galleryModel[itemIdx] : null
                            readonly property real rel: itemIdx - galleryRoot.smoothFlowPos
                            readonly property real absRel: Math.abs(rel)
                            readonly property bool isCenter: absRel < 0.35

                            visible: validItem && absRel <= 3.6
                            width: coverFlowStage.cardSpan
                            height: coverFlowStage.cardSpan
                            z: 30 - Math.round(absRel * 6)
                            x: (coverFlowStage.width - width) * 0.5 + rel * (coverFlowStage.cardSpan * 0.62)
                            y: coverFlowStage.height * 0.42 - height * 0.5
                            scale: Math.max(0.50, 1.0 - absRel * 0.17)
                            opacity: Math.max(0.0, 1.0 - absRel * 0.24)
                            transform: Rotation {
                                origin.x: flowSlot.width * 0.5
                                origin.y: flowSlot.height * 0.5
                                axis { x: 0; y: 1; z: 0 }
                                angle: Math.max(-56, Math.min(56, -flowSlot.rel * 38))
                            }

                            // Main 3D Album Sleeve Card
                            Rectangle {
                                anchors.fill: parent
                                radius: 16
                                color: "#0E1320"
                                border.color: flowSlot.isCenter ? galleryRoot.accentCol : "#36FFFFFF"
                                border.width: flowSlot.isCenter ? 2.2 : 1.0
                                clip: true

                                CustomImage {
                                    anchors.fill: parent
                                    anchors.margins: 1
                                    radius: 15
                                    pixmap: (flowSlot.trackObj && galleryRoot.musicLoader)
                                            ? galleryRoot.musicLoader.getAlbumArt(flowSlot.trackObj.file)
                                            : emptyGalleryArtHolder.pixmap
                                }

                                // Center Play Indicator Badge
                                Rectangle {
                                    visible: flowSlot.isCenter
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    anchors.margins: 10
                                    width: 38; height: 38; radius: 19
                                    color: galleryRoot.accentCol
                                    AppIcon {
                                        anchors.centerIn: parent
                                        name: (flowSlot.trackObj && galleryRoot.musicLoader && flowSlot.trackObj.index === galleryRoot.musicLoader.currentIndex && galleryRoot.musicLoader.deckActive) ? "pause" : "play"
                                        size: 16
                                        color: galleryRoot.accentOnText
                                    }
                                }
                            }

                            // Glossy Mirror Floor Reflection Beneath Each Sleeve
                            Item {
                                anchors.top: parent.bottom
                                anchors.topMargin: 8
                                anchors.left: parent.left
                                anchors.right: parent.right
                                height: flowSlot.height * 0.40
                                clip: true
                                opacity: 0.26

                                CustomImage {
                                    width: flowSlot.width
                                    height: flowSlot.height
                                    y: 0
                                    radius: 15
                                    pixmap: (flowSlot.trackObj && galleryRoot.musicLoader)
                                            ? galleryRoot.musicLoader.getAlbumArt(flowSlot.trackObj.file)
                                            : emptyGalleryArtHolder.pixmap
                                    transform: Scale { yScale: -1; origin.y: flowSlot.height * 0.5 }
                                }
                                Rectangle {
                                    anchors.fill: parent
                                    gradient: Gradient {
                                        GradientStop { position: 0.0; color: "transparent" }
                                        GradientStop { position: 0.85; color: galleryRoot.isLight ? "#F5F2EB" : "#080C16" }
                                    }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (!flowSlot.validItem) return
                                    if (Math.abs(flowSlot.itemIdx - galleryRoot.flowIndex) === 0 && galleryRoot.musicLoader && flowSlot.trackObj) {
                                        if (flowSlot.trackObj.index === galleryRoot.musicLoader.currentIndex) {
                                            galleryRoot.musicLoader.playPauseToggle()
                                        } else {
                                            galleryRoot.musicLoader.playAt(flowSlot.trackObj.index)
                                        }
                                    } else {
                                        galleryRoot.flowIndex = flowSlot.itemIdx
                                    }
                                }
                            }
                        }
                    }

                    // Bottom Focused Track Caption + Arrow Navigation Strip
                    RowLayout {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 76
                        height: 48
                        spacing: 12

                        Item { Layout.fillWidth: true }

                        Rectangle {
                            Layout.preferredWidth: 34; Layout.preferredHeight: 34; radius: 17
                            color: cfPrevMa.containsMouse ? galleryRoot.pillHover : galleryRoot.pillFill
                            border.color: galleryRoot.pillBorder; border.width: 1
                            AppIcon { anchors.centerIn: parent; name: "prev"; size: 13; color: galleryRoot.fgPrimary }
                            MouseArea {
                                id: cfPrevMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: if (galleryRoot.flowIndex > 0) galleryRoot.flowIndex -= 1
                            }
                        }

                        Column {
                            Layout.preferredWidth: Math.min(360, coverFlowStage.width * 0.48)
                            spacing: 2
                            Text {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                text: coverFlowStage.centerItem ? (coverFlowStage.centerItem.title || "") : "-"
                                color: galleryRoot.fgPrimary
                                font.family: "Segoe UI"
                                font.pixelSize: 15
                                font.bold: true
                                elide: Text.ElideRight
                            }
                            Text {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                text: coverFlowStage.centerItem
                                      ? ((coverFlowStage.centerItem.artist || "") + "  •  " + (coverFlowStage.centerIdx + 1) + " / " + coverFlowStage.totalCount)
                                      : ""
                                color: galleryRoot.fgSecondary
                                font.family: "Segoe UI"
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 34; Layout.preferredHeight: 34; radius: 17
                            color: cfNextMa.containsMouse ? galleryRoot.pillHover : galleryRoot.pillFill
                            border.color: galleryRoot.pillBorder; border.width: 1
                            AppIcon { anchors.centerIn: parent; name: "next"; size: 13; color: galleryRoot.fgPrimary }
                            MouseArea {
                                id: cfNextMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: if (galleryRoot.flowIndex < coverFlowStage.totalCount - 1) galleryRoot.flowIndex += 1
                            }
                        }

                        Item { Layout.fillWidth: true }
                    }
                }
            }
        }

        // 2B. Large Responsive 1024x1024 Album Cover Art Grid (with scrollable "Gu Nhạc Của Bạn" Hero Header)
        GridView {
            id: albumGrid
            visible: !galleryRoot.coverFlowMode && galleryRoot.galleryModel.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            onWidthChanged: {
                if (width <= 40) return
                if (!galleryRoot._settledGridOnce) {
                    galleryRoot._settledGridW = width
                    galleryRoot._settledGridOnce = true
                } else {
                    galleryResizeTimer.restart()
                }
            }

            readonly property int colCount: Math.max(2, Math.floor((galleryRoot._settledGridW + 12) / 188))
            cellWidth: Math.floor(galleryRoot._settledGridW / colCount)
            cellHeight: (cellWidth - 12) + 56

            model: galleryRoot.galleryModel

            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            header: Item {
                width: galleryRoot._settledGridW
                height: 104

                // "Gu Nhạc Của Bạn (AURALIS Wrapped)" Stats Hero Banner
                Rectangle {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 92
                    radius: 16
                    color: galleryRoot.isLight ? "#C8EBE6DC" : "#14FFFFFF"
                    border.color: galleryRoot.pillBorder
                    border.width: 1

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 10

                        // Card A: Personal Music Persona
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 12
                            color: Qt.rgba(galleryRoot.accentCol.r, galleryRoot.accentCol.g, galleryRoot.accentCol.b, galleryRoot.isLight ? 0.14 : 0.16)
                            border.color: Qt.rgba(galleryRoot.accentCol.r, galleryRoot.accentCol.g, galleryRoot.accentCol.b, 0.42)
                            border.width: 1

                            RowLayout {
                                anchors.fill: parent
                                anchors.margins: 10
                                spacing: 10
                                Rectangle {
                                    Layout.preferredWidth: 38
                                    Layout.preferredHeight: 38
                                    radius: 12
                                    color: Qt.rgba(galleryRoot.accentCol.r, galleryRoot.accentCol.g, galleryRoot.accentCol.b, 0.22)
                                    AppIcon { anchors.centerIn: parent; name: "sparkles"; size: 18; color: galleryRoot.brightAccent }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2
                                    Text {
                                        text: "GU NHẠC CỦA BẠN"
                                        color: galleryRoot.brightAccent
                                        font.family: "Cascadia Mono"
                                        font.pixelSize: 9
                                        font.bold: true
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: galleryRoot.statsData.personaBadge || "Gu Nhạc Đa Sắc"
                                        color: galleryRoot.fgPrimary
                                        font.family: "Segoe UI"
                                        font.pixelSize: 14
                                        font.bold: true
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: (galleryRoot.statsData.listeningMinutes || 0) > 0
                                              ? ("Đã nghe " + galleryRoot.statsData.listeningMinutes + " phút • " + (galleryRoot.statsData.favoriteCount || 0) + " yêu thích")
                                              : ((galleryRoot.statsData.totalTracks || 0) + " đĩa chuẩn -14 LUFS")
                                        color: galleryRoot.fgSecondary
                                        font.family: "Segoe UI"
                                        font.pixelSize: 10
                                        elide: Text.ElideRight
                                    }
                                }
                            }
                        }

                        // Card B: Top Track
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 12
                            color: galleryRoot.cardFill
                            border.color: galleryRoot.pillBorder
                            border.width: 1
                            visible: galleryRoot.width >= 680

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 10
                                spacing: 2
                                Text {
                                    text: "BÀI TÂM ĐẮC"
                                    color: galleryRoot.fgSecondary
                                    font.family: "Cascadia Mono"
                                    font.pixelSize: 9
                                    font.bold: true
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: galleryRoot.statsData.topTrackTitle || "-"
                                    color: galleryRoot.fgPrimary
                                    font.family: "Segoe UI"
                                    font.pixelSize: 13
                                    font.bold: true
                                    elide: Text.ElideRight
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: galleryRoot.statsData.topTrackArtist || ""
                                    color: galleryRoot.fgSecondary
                                    font.family: "Segoe UI"
                                    font.pixelSize: 10
                                    elide: Text.ElideRight
                                }
                            }
                        }

                        // Card C: Top Artist & Energy Balance
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 12
                            color: galleryRoot.cardFill
                            border.color: galleryRoot.pillBorder
                            border.width: 1
                            visible: galleryRoot._settledGridW >= 840

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 10
                                spacing: 2
                                Text {
                                    text: "NGHỆ SĨ NỔI BẬT"
                                    color: galleryRoot.fgSecondary
                                    font.family: "Cascadia Mono"
                                    font.pixelSize: 9
                                    font.bold: true
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: galleryRoot.statsData.topArtist || "-"
                                    color: galleryRoot.fgPrimary
                                    font.family: "Segoe UI"
                                    font.pixelSize: 13
                                    font.bold: true
                                    elide: Text.ElideRight
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: "TB " + (galleryRoot.statsData.avgBpm || 112) + " BPM • "
                                          + (galleryRoot.statsData.upbeatCount || 0) + " sôi động · "
                                          + (galleryRoot.statsData.chillCount || 0) + " chill"
                                    color: galleryRoot.brightAccent
                                    font.family: "Cascadia Mono"
                                    font.pixelSize: 10
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }
                }
            }

            footer: Item {
                width: galleryRoot._settledGridW
                height: 80
            }

            delegate: Item {
                id: cardSlot
                required property var modelData
                required property int index
                width: albumGrid.cellWidth
                height: albumGrid.cellHeight

                readonly property bool isCur: Boolean(galleryRoot.musicLoader && modelData.index === galleryRoot.musicLoader.currentIndex)

                Rectangle {
                    id: albumCard
                    anchors.fill: parent
                    anchors.margins: 6
                    radius: 14
                    color: cardSlot.isCur
                           ? Qt.rgba(galleryRoot.accentCol.r, galleryRoot.accentCol.g, galleryRoot.accentCol.b, galleryRoot.isLight ? 0.14 : 0.18)
                           : (cardMa.containsMouse ? galleryRoot.cardHover : galleryRoot.cardFill)
                    border.color: cardSlot.isCur
                                  ? galleryRoot.accentCol
                                  : (cardMa.containsMouse ? (galleryRoot.isLight ? "#550F172A" : "#42FFFFFF") : galleryRoot.pillBorder)
                    border.width: cardSlot.isCur ? 2 : 1
                    scale: cardMa.containsMouse ? 1.035 : 1.0
                    Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 7

                        Item {
                            Layout.fillWidth: true
                            Layout.preferredHeight: albumCard.width - 16

                            // Vinyl disc rim peeking on hover / active card
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.height * 0.86
                                height: width
                                radius: width / 2
                                x: (cardSlot.isCur || cardMa.containsMouse) ? (parent.width - width * 0.80) : (parent.width - width * 0.96)
                                opacity: (cardSlot.isCur || cardMa.containsMouse) ? 0.92 : 0.0
                                color: "#0B0E17"
                                border.color: "#44FFFFFF"
                                border.width: 1
                                Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                                Behavior on opacity { NumberAnimation { duration: 180 } }
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: parent.width * 0.34
                                    height: width
                                    radius: width / 2
                                    color: galleryRoot.accentCol
                                    opacity: 0.72
                                }
                            }

                            CustomImage {
                                anchors.fill: parent
                                pixmap: galleryRoot.musicLoader ? galleryRoot.musicLoader.getAlbumArt(cardSlot.modelData.file) : emptyGalleryArtHolder.pixmap
                                radius: 10
                            }

                            // Subtle specular sheen sweep on hover
                            Rectangle {
                                anchors.fill: parent
                                radius: 10
                                opacity: cardMa.containsMouse ? 0.22 : 0.0
                                Behavior on opacity { NumberAnimation { duration: 180 } }
                                gradient: Gradient {
                                    orientation: Gradient.Vertical
                                    GradientStop { position: 0.0; color: "#55FFFFFF" }
                                    GradientStop { position: 0.45; color: "#00FFFFFF" }
                                }
                            }

                            // Top-left Playing (with animated 3-bar EQ indicator) or BPM pill
                            Rectangle {
                                anchors.top: parent.top
                                anchors.left: parent.left
                                anchors.margins: 6
                                height: 18
                                width: badgeCardRow.implicitWidth + 10
                                radius: 6
                                visible: cardSlot.isCur || Boolean(cardSlot.modelData.harmonicBadge && cardSlot.modelData.harmonicBadge.length > 0)
                                color: cardSlot.isCur ? galleryRoot.accentCol : "#B8060913"
                                border.color: cardSlot.isCur ? galleryRoot.accentCol : "#35FFFFFF"
                                border.width: 1

                                RowLayout {
                                    id: badgeCardRow
                                    anchors.centerIn: parent
                                    spacing: 4
                                    Loader {
                                        active: cardSlot.isCur
                                        visible: cardSlot.isCur
                                        Layout.preferredWidth: 10
                                        Layout.preferredHeight: 10
                                        sourceComponent: Component {
                                            PlayingBarsIcon {
                                                anchors.fill: parent
                                                playing: Boolean(galleryRoot.musicLoader && galleryRoot.musicLoader.deckActive)
                                                color: galleryRoot.isLight ? "#FFFFFF" : "#060911"
                                            }
                                        }
                                    }
                                    Text {
                                        text: cardSlot.isCur ? "ĐANG PHÁT" : (cardSlot.modelData.harmonicBadge || "")
                                        color: cardSlot.isCur ? (galleryRoot.isLight ? "#FFFFFF" : "#060911") : "#F8FAFC"
                                        font.family: "Cascadia Mono"
                                        font.pixelSize: 9
                                        font.bold: true
                                    }
                                }
                            }

                            // Top-right Favorite Heart
                            Rectangle {
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.margins: 6
                                width: 24; height: 24; radius: 12
                                visible: Boolean(cardSlot.modelData.isFavorite || cardMa.containsMouse || favHeartMa.containsMouse)
                                color: "#B8060913"
                                border.color: cardSlot.modelData.isFavorite ? "#FB7185" : "#35FFFFFF"
                                border.width: 1
                                AppIcon {
                                    anchors.centerIn: parent
                                    name: cardSlot.modelData.isFavorite ? "heartFilled" : "heart"
                                    size: 12
                                    color: cardSlot.modelData.isFavorite ? "#FB7185" : "#E2E8F0"
                                }
                                MouseArea {
                                    id: favHeartMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: if (galleryRoot.musicLoader) galleryRoot.musicLoader.toggleFavorite(cardSlot.modelData.file)
                                }
                            }

                            // Bottom-right Hover Play Floating Circle (Snappy 150ms spring press)
                            Rectangle {
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.margins: 8
                                width: 34; height: 34; radius: 17
                                color: galleryRoot.accentCol
                                scale: cardMa.containsMouse ? 1.05 : 0.92
                                opacity: (cardMa.containsMouse || cardSlot.isCur) ? 1.0 : 0.0
                                Behavior on opacity { NumberAnimation { duration: 150 } }
                                Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutQuad } }
                                AppIcon {
                                    anchors.centerIn: parent
                                    name: (cardSlot.isCur && galleryRoot.musicLoader && galleryRoot.musicLoader.deckActive) ? "pause" : "play"
                                    size: 15
                                    color: galleryRoot.isLight ? "#FFFFFF" : "#060911"
                                }
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                Layout.fillWidth: true
                                text: cardSlot.modelData.title || ""
                                color: galleryRoot.fgPrimary
                                font.family: "Segoe UI"
                                font.pixelSize: 12
                                font.bold: true
                                elide: Text.ElideRight
                            }
                            Text {
                                Layout.fillWidth: true
                                text: cardSlot.modelData.artist || ""
                                color: galleryRoot.fgSecondary
                                font.family: "Segoe UI"
                                font.pixelSize: 10
                                elide: Text.ElideRight
                            }
                        }
                    }

                    MouseArea {
                        id: cardMa
                        anchors.fill: parent
                        z: -1
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!galleryRoot.musicLoader) return
                            if (cardSlot.isCur) {
                                galleryRoot.musicLoader.playPauseToggle()
                            } else {
                                galleryRoot.musicLoader.playAt(cardSlot.modelData.index)
                            }
                        }
                    }
                }
            }
        }
    }
}
