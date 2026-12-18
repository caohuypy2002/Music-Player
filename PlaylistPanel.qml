import QtQuick
import QtQuick.Layouts
import QtQuick.Dialogs
import CustomImage 1.0

Item {
    id: playlistPanel
    property var musicLoader
    property var currentTheme
    property bool isPoppedOut: false
    readonly property bool isLight: Boolean(currentTheme && currentTheme.isLight)
    property color accentCol: currentTheme ? currentTheme.accent : "#38bdf8"
    readonly property color fgPrimary: isLight ? "#0F172A" : "#FFFFFF"
    readonly property color fgSecondary: isLight ? "#334155" : "#E2E8F0"
    readonly property color fgMuted: isLight ? "#64748B" : "#94A3B8"
    readonly property color rowFill: isLight ? "#8CE2DCD0" : "#12FFFFFF"
    readonly property color rowHover: isLight ? "#BAD5CEC0" : "#22FFFFFF"
    readonly property color pillBg: isLight ? "#120F172A" : "#15FFFFFF"
    readonly property color pillHover: isLight ? "#200F172A" : "#28FFFFFF"
    readonly property color cardBorder: isLight ? "#260F172A" : "#25344D"
    readonly property color activeTextCol: isLight ? "#FFFFFF" : "#060911"

    signal requestPopout()
    signal requestClose()
    property int activeTab: 0 // 0=All, 1=Queue (Up Next), 2=Favorites, 3=Albums, 4=Artists, 5=Genres
    property int quickFilterMode: 0 // 0=Tất cả, 1=Yêu thích, 2=Karaoke AI, 3=Sôi động >115 BPM
    readonly property bool showOnlyFavorites: activeTab === 2
    property string expandedGroupName: ""
    property var upNextModel: []
    property var groupsModel: []
    readonly property var selectedGroupData: {
        if (expandedGroupName === "" || !groupsModel) return null
        for (var i = 0; i < groupsModel.length; i++) {
            if (groupsModel[i].name === expandedGroupName) return groupsModel[i]
        }
        return null
    }
    property int draggedIndex: -1
    readonly property bool compactMode: Boolean(musicLoader && musicLoader.playlistCompactMode)
    property int hoveredRowIndex: -1

    function refreshSmartViews() {
        if (!musicLoader) {
            upNextModel = []
            groupsModel = []
            return
        }
        if (!visible) return
        upNextModel = musicLoader.getUpNextList()
        if (activeTab === 3) groupsModel = musicLoader.getLibraryGroups("album")
        else if (activeTab === 4) groupsModel = musicLoader.getLibraryGroups("artist")
        else if (activeTab === 5) groupsModel = musicLoader.getLibraryGroups("genre")
        else groupsModel = []
    }

    onActiveTabChanged: {
        expandedGroupName = ""
        refreshSmartViews()
    }

    onVisibleChanged: {
        if (visible) refreshSmartViews()
    }

    function open() {
        refreshSmartViews()
    }
    function close() {
        requestClose()
    }
    function scrollActiveViewTo(yPx) {
        if (activeTab === 3 || activeTab === 4) {
            var maxGridY = Math.max(0, albumArtistGridView.contentHeight - albumArtistGridView.height)
            albumArtistGridView.contentY = Math.max(0, Math.min(yPx, maxGridY))
        } else if (activeTab === 5) {
            var maxGrpY = Math.max(0, groupsListView.contentHeight - groupsListView.height)
            groupsListView.contentY = Math.max(0, Math.min(yPx, maxGrpY))
        }
    }

    CustomImage {
        id: emptyArtHolder
        visible: false
        width: 0
        height: 0
    }

    function matchesQuickFilter(file) {
        if (!musicLoader || quickFilterMode === 0) return true
        if (quickFilterMode === 1) {
            var _favRev = musicLoader.favoriteRevision
            return musicLoader.isFavorite(file)
        }
        if (quickFilterMode === 2) {
            return musicLoader.hasKaraokeAiStem(file)
        }
        if (quickFilterMode === 3) {
            return musicLoader.getTrackBpm(file) >= 115.0
        }
        return true
    }

    function getPrevVisibleIndex(currentIdx) {
        if (!musicLoader) return -1
        var q = searchInput.text.trim().toLowerCase()
        for (var i = currentIdx - 1; i >= 0; i--) {
            var file = musicLoader.playlist[i]
            if (showOnlyFavorites && !musicLoader.isFavorite(file)) continue
            if (activeTab === 0 && !matchesQuickFilter(file)) continue
            if (q !== "" && !musicLoader.matchesSearch(file, q)) continue
            return i
        }
        return -1
    }

    function getNextVisibleIndex(currentIdx) {
        if (!musicLoader) return -1
        var q = searchInput.text.trim().toLowerCase()
        for (var i = currentIdx + 1; i < musicLoader.playlist.length; i++) {
            var file = musicLoader.playlist[i]
            if (showOnlyFavorites && !musicLoader.isFavorite(file)) continue
            if (activeTab === 0 && !matchesQuickFilter(file)) continue
            if (q !== "" && !musicLoader.matchesSearch(file, q)) continue
            return i
        }
        return -1
    }

    function countMatchingSongs() {
        if (!musicLoader || musicLoader.playlist.length === 0) return 0
        var _favRev = musicLoader.favoriteRevision
        var q = searchInput.text.trim().toLowerCase()
        var count = 0
        for (var i = 0; i < musicLoader.playlist.length; i++) {
            var file = musicLoader.playlist[i]
            var isFav = musicLoader.isFavorite(file)
            if (showOnlyFavorites && !isFav) continue
            if (activeTab === 0 && !matchesQuickFilter(file)) continue
            if (q === "" || musicLoader.matchesSearch(file, q)) {
                count++
            }
        }
        return count
    }

    // Outer Panel Surface (translucent when inside Frosted Drawer, opaque frame when Popped Out)
    Rectangle {
        anchors.fill: parent
        radius: playlistPanel.isPoppedOut ? 14 : 20
        color: playlistPanel.isPoppedOut ? (playlistPanel.isLight ? "#F5F2EB" : "#F20B0F1A") : "transparent"
        border.color: playlistPanel.isPoppedOut ? playlistPanel.cardBorder : "transparent"
        border.width: playlistPanel.isPoppedOut ? 1 : 0

        Image {
            anchors.fill: parent
            visible: playlistPanel.isPoppedOut
            source: "qrc:/Icon/cockpit-bg.svg"
            fillMode: Image.Stretch
            cache: false
            opacity: 0.45
        }

        // Global dismiss for context menu
        MouseArea {
            anchors.fill: parent
            enabled: contextMenu.opacity > 0.01
            z: 150
            onClicked: contextMenu.hide()
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 12
            spacing: 8

            // ================= 1. Header Bar =================
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 32
                spacing: 6

                Text {
                    text: {
                        if (activeTab === 1) return "Up Next (" + upNextModel.length + ")"
                        if (activeTab === 2) return "Favorites (" + (musicLoader ? musicLoader.favoriteCount : 0) + ")"
                        if (activeTab === 3) return "Albums (" + groupsModel.length + ")"
                        if (activeTab === 4) return "Artists (" + groupsModel.length + ")"
                        if (activeTab === 5) return "Genres (" + groupsModel.length + ")"
                        return "Playlist (" + (musicLoader ? musicLoader.playlist.length : 0) + ")"
                    }
                    color: playlistPanel.fgPrimary
                    font.pixelSize: 15
                    font.bold: true
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    verticalAlignment: Text.AlignVCenter
                }

                // Harmonic Camelot Flow 1-Click Setlist Sort Pill
                Rectangle {
                    id: flowSortPill
                    readonly property bool flowOn: musicLoader && musicLoader.harmonicFlowActive
                    Layout.preferredHeight: 28
                    Layout.preferredWidth: flowBtnRow.implicitWidth + 14
                    Layout.alignment: Qt.AlignVCenter
                    radius: 14
                    color: flowOn
                           ? Qt.rgba(playlistPanel.accentCol.r, playlistPanel.accentCol.g, playlistPanel.accentCol.b, 0.24)
                           : (flowBtnMouse.containsMouse ? playlistPanel.pillHover : playlistPanel.pillBg)
                    border.color: flowOn ? playlistPanel.accentCol : playlistPanel.cardBorder
                    border.width: 1

                    RowLayout {
                        id: flowBtnRow
                        anchors.centerIn: parent
                        spacing: 4
                        AppIcon { name: "sparkles"; size: 11; color: flowSortPill.flowOn ? playlistPanel.accentCol : playlistPanel.fgSecondary }
                        Text {
                            text: "Flow"
                            color: flowSortPill.flowOn ? playlistPanel.accentCol : playlistPanel.fgPrimary
                            font.pixelSize: 11
                            font.bold: true
                            verticalAlignment: Text.AlignVCenter
                        }
                    }

                    MouseArea {
                        id: flowBtnMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (musicLoader) {
                                musicLoader.sortPlaylistHarmonically(true)
                                playlistPanel.refreshSmartViews()
                            }
                        }
                    }
                }

                // Add Folder Button
                Rectangle {
                    Layout.preferredHeight: 28
                    Layout.preferredWidth: addFolderRow.implicitWidth + 16
                    Layout.alignment: Qt.AlignVCenter
                    radius: 14
                    color: addFolderBtnMouse.containsMouse ? playlistPanel.pillHover : playlistPanel.pillBg
                    border.color: playlistPanel.cardBorder
                    border.width: 1

                    RowLayout {
                        id: addFolderRow
                        anchors.centerIn: parent
                        spacing: 4
                        AppIcon { name: "folderPlus"; size: 12; color: playlistPanel.fgSecondary }
                        Text { text: "Folder"; color: playlistPanel.fgPrimary; font.pixelSize: 11; font.bold: true; verticalAlignment: Text.AlignVCenter }
                    }

                    MouseArea {
                        id: addFolderBtnMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: playlistFolderDialog.open()
                    }
                }

                // Add Files Button
                Rectangle {
                    Layout.preferredHeight: 28
                    Layout.preferredWidth: addFilesRow.implicitWidth + 16
                    Layout.alignment: Qt.AlignVCenter
                    radius: 14
                    color: addFilesBtnMouse.containsMouse ? playlistPanel.pillHover : playlistPanel.pillBg
                    border.color: playlistPanel.cardBorder
                    border.width: 1

                    RowLayout {
                        id: addFilesRow
                        anchors.centerIn: parent
                        spacing: 4
                        AppIcon { name: "filePlus"; size: 12; color: playlistPanel.fgSecondary }
                        Text { text: "Files"; color: playlistPanel.fgPrimary; font.pixelSize: 11; font.bold: true; verticalAlignment: Text.AlignVCenter }
                    }

                    MouseArea {
                        id: addFilesBtnMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: playlistFileDialog.open()
                    }
                }

                // Pop-out to Native Window Button
                Rectangle {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    Layout.alignment: Qt.AlignVCenter
                    radius: 14
                    visible: !playlistPanel.isPoppedOut
                    color: popoutArea.containsMouse ? playlistPanel.pillHover : playlistPanel.pillBg
                    border.color: playlistPanel.cardBorder
                    border.width: 1
                    AppIcon { anchors.centerIn: parent; name: "popout"; size: 12; color: playlistPanel.fgSecondary }
                    MouseArea {
                        id: popoutArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: playlistPanel.requestPopout()
                    }
                }

                // Close Button
                Rectangle {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    Layout.alignment: Qt.AlignVCenter
                    radius: 14
                    color: closeArea.containsMouse ? "#F43F5E" : playlistPanel.pillBg

                    Behavior on color { ColorAnimation { duration: 120 } }

                    AppIcon {
                        anchors.centerIn: parent
                        name: "close"
                        size: 12
                        color: closeArea.containsMouse ? "#FFFFFF" : playlistPanel.fgPrimary
                    }

                    MouseArea {
                        id: closeArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: playlistPanel.close()
                    }
                }
            }

            // ================= 1.5 Smart Library & Queue Tab Strip =================
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                radius: 10
                color: playlistPanel.isLight ? "#E2DCD0" : "#101724"
                border.color: playlistPanel.cardBorder
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 3
                    spacing: 3

                    Repeater {
                        model: [
                            { idx: 0, label: "All" },
                            { idx: 1, label: "Up Next" },
                            { idx: 2, label: "Fav" },
                            { idx: 3, label: "Albums" },
                            { idx: 4, label: "Artists" },
                            { idx: 5, label: "Genres" }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 7
                            readonly property bool isSel: playlistPanel.activeTab === modelData.idx
                            color: isSel ? playlistPanel.accentCol : (tabMouse.containsMouse ? playlistPanel.pillHover : "transparent")
                            Behavior on color { ColorAnimation { duration: 120 } }

                            Text {
                                anchors.centerIn: parent
                                text: modelData.label
                                color: isSel ? playlistPanel.activeTextCol : playlistPanel.fgMuted
                                font.pixelSize: 11
                                font.bold: true
                            }

                            MouseArea {
                                id: tabMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: playlistPanel.activeTab = modelData.idx
                            }
                        }
                    }
                }
            }

            // ================= 2. Modern Cockpit Search Bar + Spotify Density Toggle =================
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

            Rectangle {
                id: searchBar
                Layout.fillWidth: true
                Layout.preferredHeight: 34
                radius: 8
                color: searchInput.activeFocus ? playlistPanel.rowHover : playlistPanel.pillBg
                border.color: searchInput.activeFocus ? playlistPanel.accentCol : playlistPanel.cardBorder
                border.width: 1

                Behavior on border.color { ColorAnimation { duration: 150 } }
                Behavior on color { ColorAnimation { duration: 150 } }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 8
                    spacing: 8

                    AppIcon {
                        name: "search"
                        size: 13
                        color: searchInput.text.length > 0 ? playlistPanel.accentCol : playlistPanel.fgMuted
                    }

                    TextInput {
                        id: searchInput
                        Layout.fillWidth: true
                        font.pixelSize: 12
                        color: playlistPanel.fgPrimary
                        clip: true
                        selectByMouse: true

                        Text {
                            text: "Tìm bài hát, ca sĩ, album, thể loại..."
                            color: playlistPanel.fgMuted
                            font.pixelSize: 12
                            visible: !searchInput.text && !searchInput.activeFocus
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    // Clear search button (✕)
                    Rectangle {
                        visible: searchInput.text.length > 0
                        Layout.preferredWidth: 18
                        Layout.preferredHeight: 18
                        radius: 9
                        color: clearSearchArea.containsMouse ? playlistPanel.pillHover : playlistPanel.pillBg

                        AppIcon {
                            anchors.centerIn: parent
                            name: "close"
                            size: 9
                            color: playlistPanel.fgPrimary
                        }

                        MouseArea {
                            id: clearSearchArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                searchInput.text = ""
                                searchInput.forceActiveFocus()
                            }
                        }
                    }
                }
            }

            // List / Compact Density Switcher (Spotify-inspired)
            Rectangle {
                visible: playlistPanel.activeTab === 0 || playlistPanel.activeTab === 2
                Layout.preferredHeight: 34
                Layout.preferredWidth: densityRow.implicitWidth + 14
                radius: 8
                color: playlistPanel.compactMode
                       ? Qt.rgba(playlistPanel.accentCol.r, playlistPanel.accentCol.g, playlistPanel.accentCol.b, 0.22)
                       : (densityMa.containsMouse ? playlistPanel.pillHover : playlistPanel.pillBg)
                border.color: playlistPanel.compactMode ? playlistPanel.accentCol : playlistPanel.cardBorder
                border.width: 1

                RowLayout {
                    id: densityRow
                    anchors.centerIn: parent
                    spacing: 4
                    AppIcon {
                        name: "queue"
                        size: 11
                        color: playlistPanel.compactMode ? playlistPanel.accentCol : playlistPanel.fgSecondary
                    }
                    Text {
                        text: playlistPanel.compactMode ? "Compact" : "List"
                        color: playlistPanel.compactMode ? playlistPanel.accentCol : playlistPanel.fgPrimary
                        font.pixelSize: 11
                        font.bold: true
                    }
                }

                MouseArea {
                    id: densityMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (musicLoader) musicLoader.setPlaylistCompactMode(!playlistPanel.compactMode)
                }
            }
            }

            // ================= 2.5 Quick Filter Chips (Tab All) =================
            RowLayout {
                Layout.fillWidth: true
                spacing: 5
                visible: playlistPanel.activeTab === 0

                Repeater {
                    model: [
                        { m: 0, l: "Tất cả" },
                        { m: 1, l: "Yêu thích" },
                        { m: 2, l: "Karaoke AI" },
                        { m: 3, l: "Sôi động >115" }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool sel: playlistPanel.quickFilterMode === modelData.m
                        Layout.fillWidth: true
                        Layout.preferredHeight: 24
                        radius: 12
                        color: sel
                               ? playlistPanel.accentCol
                               : (qfChipMa.containsMouse ? playlistPanel.rowHover : playlistPanel.pillBg)
                        border.color: sel ? playlistPanel.accentCol : playlistPanel.cardBorder
                        border.width: 1

                        Text {
                            anchors.centerIn: parent
                            text: modelData.l
                            color: sel ? playlistPanel.activeTextCol : playlistPanel.fgSecondary
                            font.family: "Segoe UI"
                            font.pixelSize: 10
                            font.bold: sel
                            elide: Text.ElideRight
                        }

                        MouseArea {
                            id: qfChipMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: playlistPanel.quickFilterMode = (playlistPanel.quickFilterMode === modelData.m && modelData.m !== 0) ? 0 : modelData.m
                        }
                    }
                }
            }

            // ================= 3. Playlist Area with Empty States & ListView =================
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                // A. Empty State: No songs in library
                ColumnLayout {
                    anchors.centerIn: parent
                    visible: !musicLoader || musicLoader.playlist.length === 0
                    spacing: 8
                    z: 5

                    AppIcon {
                        name: "folder"
                        size: 38
                        color: "#64748B"
                        Layout.alignment: Qt.AlignHCenter
                    }

                    Text {
                        text: "Danh sách phát đang trống"
                        color: playlistPanel.fgPrimary
                        font.pixelSize: 14
                        font.bold: true
                        Layout.alignment: Qt.AlignHCenter
                    }

                    Text {
                        text: "Kéo thả tệp nhạc hoặc thư mục vào đây,\nhoặc dùng nút '+ Folder' / '+ Files' ở trên."
                        color: playlistPanel.fgMuted
                        font.pixelSize: 11
                        Layout.alignment: Qt.AlignHCenter
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        Layout.maximumWidth: 260
                    }
                }

                // B. Empty State: No Favorites
                ColumnLayout {
                    anchors.centerIn: parent
                    visible: (musicLoader && musicLoader.playlist.length > 0) &&
                             showOnlyFavorites &&
                             musicLoader.favoriteCount === 0
                    spacing: 8
                    z: 5

                    AppIcon {
                        name: "heart"
                        size: 38
                        color: "#FB7185"
                        Layout.alignment: Qt.AlignHCenter
                    }

                    Text {
                        text: "Chưa có bài hát yêu thích"
                        color: playlistPanel.fgPrimary
                        font.pixelSize: 14
                        font.bold: true
                        Layout.alignment: Qt.AlignHCenter
                    }

                    Text {
                        text: "Nhấn biểu tượng trái tim ở bất kỳ bài hát nào để thêm vào Yêu thích."
                        color: playlistPanel.fgMuted
                        font.pixelSize: 11
                        Layout.alignment: Qt.AlignHCenter
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        Layout.maximumWidth: 240
                    }
                }

                // C. Empty State: Search or Quick Filter yielded 0 results
                ColumnLayout {
                    anchors.centerIn: parent
                    visible: (playlistPanel.activeTab === 0 || playlistPanel.activeTab === 2) &&
                             (musicLoader && musicLoader.playlist.length > 0) &&
                             (searchInput.text.trim().length > 0 || (playlistPanel.activeTab === 0 && playlistPanel.quickFilterMode !== 0)) &&
                             playlistPanel.countMatchingSongs() === 0
                    spacing: 8
                    z: 5

                    AppIcon {
                        name: "search"
                        size: 36
                        color: playlistPanel.fgMuted
                        Layout.alignment: Qt.AlignHCenter
                    }

                    Text {
                        text: "Không tìm thấy bài hát phù hợp"
                        color: playlistPanel.fgPrimary
                        font.pixelSize: 14
                        font.bold: true
                        Layout.alignment: Qt.AlignHCenter
                    }

                    Text {
                        text: searchInput.text.trim().length > 0
                              ? ("Không có kết quả cho \"" + searchInput.text.trim() + "\".")
                              : "Thử đổi thẻ lọc nhanh hoặc xóa bộ lọc hiện tại."
                        color: playlistPanel.fgMuted
                        font.pixelSize: 11
                        Layout.alignment: Qt.AlignHCenter
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        Layout.maximumWidth: 240
                    }

                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: clearFilterLbl.implicitWidth + 24
                        Layout.preferredHeight: 28
                        radius: 14
                        color: clearBtnMouse.containsMouse ? playlistPanel.accentCol : playlistPanel.pillBg
                        border.color: clearBtnMouse.containsMouse ? playlistPanel.accentCol : playlistPanel.cardBorder
                        border.width: 1

                        Text {
                            id: clearFilterLbl
                            anchors.centerIn: parent
                            text: "Xóa bộ lọc"
                            color: clearBtnMouse.containsMouse ? playlistPanel.activeTextCol : playlistPanel.fgPrimary
                            font.pixelSize: 11
                            font.bold: true
                        }

                        MouseArea {
                            id: clearBtnMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                searchInput.text = ""
                                playlistPanel.quickFilterMode = 0
                            }
                        }
                    }
                }

                // Playlist ListView (All & Favorites)
                ListView {
                    id: listView
                    anchors.fill: parent
                    visible: playlistPanel.activeTab === 0 || playlistPanel.activeTab === 2
                    model: musicLoader ? musicLoader.playlist : []
                    spacing: 0
                    clip: true

                    delegate: Item {
                        id: rowCard
                        width: listView.width
                        clip: true

                        readonly property bool isFav: {
                            if (!musicLoader) return false
                            var _rev = musicLoader.favoriteRevision
                            return musicLoader.isFavorite(modelData)
                        }

                        readonly property bool matchesSearch: {
                            var q = searchInput.text.trim()
                            if (q === "") return true
                            return musicLoader ? musicLoader.matchesSearch(modelData, q) : true
                        }

                        readonly property bool isCurrentRow: Boolean(musicLoader && index === musicLoader.currentIndex)
                        readonly property bool isHovered: rowMouse.containsMouse
                        readonly property bool matchesQuick: playlistPanel.activeTab !== 0 || playlistPanel.matchesQuickFilter(modelData)

                        visible: (!showOnlyFavorites || isFav) && matchesSearch && matchesQuick
                        height: visible ? (playlistPanel.compactMode ? 40 : 61) : 0

                        Rectangle {
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: rowCard.visible ? (playlistPanel.compactMode ? 36 : 56) : 0
                            radius: playlistPanel.compactMode ? 6 : 8
                            color: {
                                if (rowCard.isCurrentRow) return Qt.rgba(playlistPanel.accentCol.r, playlistPanel.accentCol.g, playlistPanel.accentCol.b, 0.16)
                                if (rowCard.isHovered) return playlistPanel.rowHover
                                return playlistPanel.compactMode ? "transparent" : playlistPanel.rowFill
                            }
                            border.color: rowCard.isCurrentRow ? playlistPanel.accentCol : "transparent"
                            border.width: rowCard.isCurrentRow ? 1 : 0
                        }

                        // Apple Music hairline separator (hides above & below active/hovered row)
                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: playlistPanel.compactMode ? 34 : 52
                            anchors.rightMargin: 10
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 2
                            height: 1
                            color: playlistPanel.fgPrimary
                            opacity: (!rowCard.visible || rowCard.isCurrentRow || rowCard.isHovered
                                      || playlistPanel.hoveredRowIndex === (index + 1)
                                      || (musicLoader && musicLoader.currentIndex === (index + 1)))
                                     ? 0.0 : (playlistPanel.isLight ? 0.10 : 0.07)
                            Behavior on opacity { NumberAnimation { duration: 120 } }
                        }

                        // Drop Target Indicator Line for drag reordering
                        Rectangle {
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: 2
                            color: playlistPanel.accentCol
                            visible: rowDropArea.containsDrag && playlistPanel.draggedIndex !== index
                            z: 10
                        }

                        DropArea {
                            id: rowDropArea
                            anchors.fill: parent
                            anchors.bottomMargin: 5
                            keys: ["playlist-item-reorder"]
                            onDropped: (drop) => {
                                if (playlistPanel.draggedIndex >= 0 && playlistPanel.draggedIndex !== index) {
                                    musicLoader.moveItem(playlistPanel.draggedIndex, index)
                                }
                                playlistPanel.draggedIndex = -1
                                dragProxy.visible = false
                            }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.bottomMargin: 5
                            anchors.leftMargin: 6
                            anchors.rightMargin: 8
                            spacing: 6

                            // 1. Drag Handle for Reordering
                            Rectangle {
                                Layout.preferredWidth: 18
                                Layout.preferredHeight: 36
                                color: "transparent"
                                Layout.alignment: Qt.AlignVCenter

                                AppIcon {
                                    anchors.centerIn: parent
                                    name: "dragHandle"
                                    size: 13
                                    color: dragHandleArea.containsMouse ? playlistPanel.accentCol : "#64748B"
                                }

                                MouseArea {
                                    id: dragHandleArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    preventStealing: true
                                    cursorShape: Qt.SizeVerCursor
                                    drag.target: dragProxy
                                    drag.axis: Drag.YAxis

                                    onPressed: {
                                        playlistPanel.draggedIndex = index
                                        dragProxy.title = musicLoader.getTitle(modelData)
                                        dragProxy.artist = musicLoader.getArtist(modelData)
                                        var pt = mapToItem(playlistPanel, 0, 0)
                                        dragProxy.x = 20
                                        dragProxy.y = Math.max(48, Math.min(playlistPanel.height - dragProxy.height - 12, pt.y))
                                        dragProxy.visible = true
                                    }

                                    onReleased: {
                                        if (dragProxy.Drag.active) {
                                            dragProxy.Drag.drop()
                                        }
                                        playlistPanel.draggedIndex = -1
                                        dragProxy.visible = false
                                    }
                                }
                            }

                            // 2. Track Number / PlayingBars / Hover-to-Play Indicator
                            Item {
                                Layout.preferredWidth: 20
                                Layout.preferredHeight: 20

                                Loader {
                                    anchors.centerIn: parent
                                    width: 14
                                    height: 14
                                    active: rowCard.isCurrentRow && !rowCard.isHovered
                                    visible: active
                                    sourceComponent: Component {
                                        PlayingBarsIcon {
                                            anchors.fill: parent
                                            playing: Boolean(musicLoader && musicLoader.deckActive)
                                            color: playlistPanel.accentCol
                                        }
                                    }
                                }

                                AppIcon {
                                    anchors.centerIn: parent
                                    visible: (rowCard.isCurrentRow && rowCard.isHovered) || (!rowCard.isCurrentRow && rowCard.isHovered)
                                    name: (rowCard.isCurrentRow && musicLoader && musicLoader.playing) ? "pause" : "play"
                                    size: 11
                                    color: playlistPanel.accentCol
                                }

                                Text {
                                    anchors.centerIn: parent
                                    visible: !rowCard.isCurrentRow && !rowCard.isHovered
                                    text: (index + 1)
                                    color: "#64748B"
                                    font.family: "Cascadia Mono"
                                    font.pixelSize: 11
                                    font.bold: true
                                }
                            }

                            // 3. Album Art Thumbnail
                            Rectangle {
                                Layout.preferredWidth: playlistPanel.compactMode ? 24 : 40
                                Layout.preferredHeight: Layout.preferredWidth
                                radius: playlistPanel.compactMode ? 4 : 6
                                clip: true
                                color: "#141822"

                                CustomImage {
                                    anchors.fill: parent
                                    pixmap: musicLoader.getAlbumArt(modelData)
                                }
                            }

                            // 4. Title & Artist (2-Line List vs 1-Line Compact)
                            GridLayout {
                                columns: playlistPanel.compactMode ? 2 : 1
                                rowSpacing: 2
                                columnSpacing: 8
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter

                                Text {
                                    text: musicLoader.getTitle(modelData)
                                    font.pixelSize: playlistPanel.compactMode ? 12 : 13
                                    font.bold: rowCard.isCurrentRow
                                    color: rowCard.isCurrentRow ? playlistPanel.fgPrimary : playlistPanel.fgSecondary
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }

                                RowLayout {
                                    Layout.fillWidth: !playlistPanel.compactMode
                                    Layout.maximumWidth: playlistPanel.compactMode ? 136 : 9999
                                    spacing: 6
                                    Text {
                                        text: musicLoader.getArtist(modelData)
                                        font.pixelSize: 11
                                        color: playlistPanel.fgMuted
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                    Rectangle {
                                        readonly property string hBadge: musicLoader ? musicLoader.getTrackHarmonicBadge(modelData) : ""
                                        visible: hBadge.length > 0 && (!playlistPanel.compactMode || playlistPanel.width >= 390)
                                        Layout.preferredHeight: 15
                                        Layout.preferredWidth: hBadgeTxt.implicitWidth + 8
                                        radius: 4
                                        color: Qt.rgba(playlistPanel.accentCol.r, playlistPanel.accentCol.g, playlistPanel.accentCol.b, 0.14)
                                        border.color: Qt.rgba(playlistPanel.accentCol.r, playlistPanel.accentCol.g, playlistPanel.accentCol.b, 0.32)
                                        border.width: 1
                                        Text {
                                            id: hBadgeTxt
                                            anchors.centerIn: parent
                                            text: parent.hBadge
                                            color: playlistPanel.isLight ? Qt.darker(playlistPanel.accentCol, 1.15) : Qt.lighter(playlistPanel.accentCol, 1.45)
                                            font.family: "Cascadia Mono"
                                            font.pixelSize: 9
                                            font.bold: true
                                        }
                                    }
                                }
                            }

                            // 5. Action Controls Group: [▲] [▼] [❤️] [✕]
                            RowLayout {
                                spacing: 3
                                Layout.alignment: Qt.AlignVCenter

                                // Move Up Button (▲)
                                Rectangle {
                                    Layout.preferredWidth: 22
                                    Layout.preferredHeight: 22
                                    radius: 11
                                    property int prevIdx: playlistPanel.getPrevVisibleIndex(index)
                                    property bool canMoveUp: prevIdx !== -1
                                    color: upMouse.containsMouse && canMoveUp ? playlistPanel.pillHover : "transparent"
                                    opacity: canMoveUp ? (upMouse.containsMouse ? 1.0 : 0.6) : 0.15

                                    AppIcon {
                                        anchors.centerIn: parent
                                        name: "chevronUp"
                                        size: 10
                                        color: playlistPanel.fgPrimary
                                    }

                                    MouseArea {
                                        id: upMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: parent.canMoveUp ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: {
                                            if (parent.canMoveUp && musicLoader) {
                                                musicLoader.moveItem(index, parent.prevIdx)
                                            }
                                        }
                                    }
                                }

                                // Move Down Button (▼)
                                Rectangle {
                                    Layout.preferredWidth: 22
                                    Layout.preferredHeight: 22
                                    radius: 11
                                    property int nextIdx: playlistPanel.getNextVisibleIndex(index)
                                    property bool canMoveDown: nextIdx !== -1
                                    color: downMouse.containsMouse && canMoveDown ? playlistPanel.pillHover : "transparent"
                                    opacity: canMoveDown ? (downMouse.containsMouse ? 1.0 : 0.6) : 0.15

                                    AppIcon {
                                        anchors.centerIn: parent
                                        name: "chevronDown"
                                        size: 10
                                        color: playlistPanel.fgPrimary
                                    }

                                    MouseArea {
                                        id: downMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: parent.canMoveDown ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: {
                                            if (parent.canMoveDown && musicLoader) {
                                                musicLoader.moveItem(index, parent.nextIdx)
                                            }
                                        }
                                    }
                                }

                                // Heart (Favorite) Toggle
                                Rectangle {
                                    Layout.preferredWidth: 26
                                    Layout.preferredHeight: 26
                                    radius: 13
                                    color: itemFavArea.containsMouse ? "#20ffffff" : "transparent"

                                    AppIcon {
                                        anchors.centerIn: parent
                                        name: isFav ? "heartFilled" : "heart"
                                        size: 14
                                        color: isFav ? "#FB7185" : (itemFavArea.containsMouse ? "#E2E8F0" : "#64748B")
                                        scale: isFav ? 1.15 : 1.0
                                        Behavior on scale {
                                            NumberAnimation { duration: 150; easing.type: Easing.OutBack }
                                        }
                                    }

                                    MouseArea {
                                        id: itemFavArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (musicLoader) musicLoader.toggleFavorite(modelData)
                                        }
                                    }
                                }

                                // Delete Button (Remove from Playlist)
                                Rectangle {
                                    Layout.preferredWidth: 22
                                    Layout.preferredHeight: 22
                                    radius: 11
                                    color: delArea.containsMouse ? "#30ff4757" : "transparent"

                                    AppIcon {
                                        anchors.centerIn: parent
                                        name: "close"
                                        size: 10
                                        color: delArea.containsMouse ? "#FB7185" : "#64748B"
                                    }

                                    MouseArea {
                                        id: delArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (musicLoader) musicLoader.removeMusicAt(index)
                                        }
                                    }
                                }
                            }
                        }

                        // Left Click to Play / Toggle Current, Right Click for Context Menu
                        MouseArea {
                            id: rowMouse
                            anchors.fill: parent
                            anchors.leftMargin: 22 // Don't cover drag handle
                            anchors.rightMargin: 110 // Don't cover action buttons
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onEntered: playlistPanel.hoveredRowIndex = index
                            onExited: if (playlistPanel.hoveredRowIndex === index) playlistPanel.hoveredRowIndex = -1
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.RightButton) {
                                    var pt = mapToItem(playlistPanel, mouse.x, mouse.y)
                                    contextMenu.showAt(pt.x, pt.y, index, modelData)
                                } else {
                                    contextMenu.hide()
                                    if (musicLoader) {
                                        if (rowCard.isCurrentRow) musicLoader.playPauseToggle()
                                        else musicLoader.playAt(index)
                                    }
                                }
                            }
                        }
                    }

                    Connections {
                        target: musicLoader
                        function onPlaylistChanged() {
                            playlistPanel.refreshSmartViews()
                        }
                        function onCurrentSongChanged() {
                            if (playlistPanel.visible) {
                                listView.forceLayout()
                                playlistPanel.refreshSmartViews()
                            }
                        }
                        function onFavoriteChanged() {
                            // isFav will be re-evaluated automatically via favoriteRevision binding
                        }
                        function onShuffleChanged() {
                            playlistPanel.refreshSmartViews()
                        }
                        function onRepeatModeChanged() {
                            playlistPanel.refreshSmartViews()
                        }
                    }
                }

                // Up Next Queue View (Tab 1)
                ListView {
                    id: queueListView
                    anchors.fill: parent
                    visible: playlistPanel.activeTab === 1
                    model: playlistPanel.upNextModel
                    spacing: 5
                    clip: true

                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        readonly property string q: searchInput.text.trim().toLowerCase()
                        readonly property bool matches: q === "" ||
                                                        modelData.title.toLowerCase().indexOf(q) >= 0 ||
                                                        modelData.artist.toLowerCase().indexOf(q) >= 0 ||
                                                        modelData.album.toLowerCase().indexOf(q) >= 0
                        width: queueListView.width
                        visible: matches
                        height: visible ? 54 : 0
                        clip: true
                        radius: 8
                        color: qMouse.containsMouse ? playlistPanel.rowHover : playlistPanel.rowFill
                        border.color: playlistPanel.cardBorder
                        border.width: 1

                        MouseArea {
                            id: qMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (musicLoader) musicLoader.playAt(modelData.index)
                            }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 10

                            Rectangle {
                                Layout.preferredWidth: 26
                                Layout.preferredHeight: 22
                                radius: 6
                                color: Qt.rgba(playlistPanel.accentCol.r, playlistPanel.accentCol.g, playlistPanel.accentCol.b, 0.16)
                                Text {
                                    anchors.centerIn: parent
                                    text: "#" + (index + 1)
                                    color: playlistPanel.accentCol
                                    font.pixelSize: 10
                                    font.bold: true
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                Text {
                                    text: modelData.title
                                    color: playlistPanel.fgPrimary
                                    font.pixelSize: 13
                                    font.bold: true
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    Text {
                                        text: modelData.artist + (modelData.album && modelData.album !== "-" ? (" • " + modelData.album) : "")
                                        color: playlistPanel.fgMuted
                                        font.pixelSize: 11
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                    Rectangle {
                                        visible: Boolean(modelData.harmonicBadge && modelData.harmonicBadge.length > 0)
                                        Layout.preferredHeight: 15
                                        Layout.preferredWidth: qBadgeTxt.implicitWidth + 8
                                        radius: 4
                                        color: Qt.rgba(playlistPanel.accentCol.r, playlistPanel.accentCol.g, playlistPanel.accentCol.b, 0.14)
                                        Text {
                                            id: qBadgeTxt
                                            anchors.centerIn: parent
                                            text: modelData.harmonicBadge || ""
                                            color: playlistPanel.isLight ? Qt.darker(playlistPanel.accentCol, 1.15) : Qt.lighter(playlistPanel.accentCol, 1.45)
                                            font.family: "Cascadia Mono"
                                            font.pixelSize: 9
                                            font.bold: true
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                Layout.preferredHeight: 24
                                Layout.preferredWidth: playNextTxt.implicitWidth + 12
                                radius: 7
                                color: nextQArea.containsMouse ? playlistPanel.accentCol : playlistPanel.pillBg
                                border.color: playlistPanel.cardBorder
                                Text {
                                    id: playNextTxt
                                    anchors.centerIn: parent
                                    text: "Top ↑"
                                    color: nextQArea.containsMouse ? playlistPanel.activeTextCol : playlistPanel.fgSecondary
                                    font.pixelSize: 10
                                    font.bold: true
                                }
                                MouseArea {
                                    id: nextQArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (musicLoader) {
                                            musicLoader.playNext(modelData.index)
                                            playlistPanel.refreshSmartViews()
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Filtered groups helper list (prevents empty cells in GridView during search)
                readonly property var filteredGroups: {
                    var src = playlistPanel.groupsModel || []
                    var q = searchInput.text.trim().toLowerCase()
                    if (q === "") return src
                    var out = []
                    for (var i = 0; i < src.length; i++) {
                        if (src[i].name && src[i].name.toLowerCase().indexOf(q) >= 0) {
                            out.push(src[i])
                        }
                    }
                    return out
                }

                // 2-Column Apple Music Cover Art Grid (Albums Tab 3 & Artists Tab 4)
                GridView {
                    id: albumArtistGridView
                    anchors.fill: parent
                    visible: (playlistPanel.activeTab === 3 || playlistPanel.activeTab === 4) && playlistPanel.selectedGroupData === null
                    model: visible ? parent.filteredGroups : []
                    cellWidth: Math.max(120, Math.floor(width / 2))
                    cellHeight: Math.round(cellWidth * 1.16)
                    cacheBuffer: 1200
                    clip: true

                    delegate: Item {
                        id: tileSlot
                        required property var modelData
                        width: albumArtistGridView.cellWidth
                        height: albumArtistGridView.cellHeight

                        Rectangle {
                            id: tileCard
                            anchors.fill: parent
                            anchors.margins: 5
                            radius: 12
                            color: tileMa.containsMouse ? playlistPanel.rowHover : playlistPanel.rowFill
                            border.color: tileMa.containsMouse ? playlistPanel.accentCol : playlistPanel.cardBorder
                            border.width: 1

                            MouseArea {
                                id: tileMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: playlistPanel.expandedGroupName = tileSlot.modelData.name
                            }

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 8
                                spacing: 7

                                // Square Artwork Container + Hover Play Badge + Count Chip
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    Layout.preferredWidth: Math.max(80, tileCard.width - 16)
                                    Layout.preferredHeight: Math.max(80, tileCard.width - 16)
                                    radius: 9
                                    color: "#0F172A"
                                    border.color: "#22FFFFFF"
                                    border.width: 1
                                    clip: true

                                    CustomImage {
                                        id: tileCoverImg
                                        anchors.fill: parent
                                        radius: 8
                                        visible: Boolean(playlistPanel.musicLoader && tileSlot.modelData && tileSlot.modelData.coverFile)
                                        pixmap: (playlistPanel.musicLoader && tileSlot.modelData && tileSlot.modelData.coverFile)
                                                ? playlistPanel.musicLoader.getAlbumArt(tileSlot.modelData.coverFile)
                                                : emptyArtHolder.pixmap
                                    }

                                    // Fallback Initial Monogram when cover missing
                                    Text {
                                        anchors.centerIn: parent
                                        visible: !(playlistPanel.musicLoader && tileSlot.modelData && tileSlot.modelData.coverFile)
                                        text: (tileSlot.modelData && tileSlot.modelData.name) ? tileSlot.modelData.name.charAt(0).toUpperCase() : "?"
                                        color: "#475569"
                                        font.family: "Segoe UI"
                                        font.pixelSize: 28
                                        font.bold: true
                                    }

                                    // Track count micro badge top-right
                                    Rectangle {
                                        anchors.top: parent.top
                                        anchors.right: parent.right
                                        anchors.margins: 6
                                        height: 18
                                        width: cntTxt.implicitWidth + 10
                                        radius: 9
                                        color: "#BA060911"
                                        border.color: "#28FFFFFF"
                                        Text {
                                            id: cntTxt
                                            anchors.centerIn: parent
                                            text: tileSlot.modelData ? tileSlot.modelData.count : 0
                                            color: "#E2E8F0"
                                            font.family: "Cascadia Mono"
                                            font.pixelSize: 9
                                            font.bold: true
                                        }
                                    }

                                    // Floating Quick Play Circular Button
                                    Rectangle {
                                        anchors.right: parent.right
                                        anchors.bottom: parent.bottom
                                        anchors.margins: 7
                                        width: 30; height: 30; radius: 15
                                        color: gridPlayMa.containsMouse ? playlistPanel.accentCol : "#DE090E1B"
                                        border.color: playlistPanel.accentCol
                                        border.width: 1
                                        opacity: (tileMa.containsMouse || gridPlayMa.containsMouse) ? 1.0 : 0.78
                                        Behavior on opacity { NumberAnimation { duration: 150 } }

                                        AppIcon {
                                            anchors.centerIn: parent
                                            name: "play"
                                            size: 11
                                            color: gridPlayMa.containsMouse ? playlistPanel.activeTextCol : playlistPanel.accentCol
                                        }

                                        MouseArea {
                                            id: gridPlayMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (playlistPanel.musicLoader && tileSlot.modelData) playlistPanel.musicLoader.playGroup(tileSlot.modelData.trackIndices)
                                            }
                                        }
                                    }
                                }

                                // Album / Artist Label
                                Text {
                                    Layout.fillWidth: true
                                    text: (tileSlot.modelData && tileSlot.modelData.name) ? tileSlot.modelData.name : "Unknown"
                                    color: playlistPanel.fgPrimary
                                    font.family: "Segoe UI"
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }
                }

                // Inline Detail View when an Album/Artist Tile is clicked
                ColumnLayout {
                    id: selectedGroupDetailView
                    anchors.fill: parent
                    visible: (playlistPanel.activeTab === 3 || playlistPanel.activeTab === 4) && playlistPanel.selectedGroupData !== null
                    spacing: 8

                    // Header Strip (Back + Artwork + Group Title + Play All)
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 68
                        radius: 12
                        color: playlistPanel.isLight ? "#ECE7DC" : "#181E2E"
                        border.color: Qt.rgba(playlistPanel.accentCol.r, playlistPanel.accentCol.g, playlistPanel.accentCol.b, 0.45)
                        border.width: 1

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 10

                            Rectangle {
                                Layout.preferredWidth: 28
                                Layout.preferredHeight: 28
                                radius: 8
                                color: backGrpMa.containsMouse ? playlistPanel.pillHover : playlistPanel.pillBg
                                border.color: playlistPanel.cardBorder
                                Text { anchors.centerIn: parent; text: "←"; color: playlistPanel.fgPrimary; font.pixelSize: 13; font.bold: true }
                                MouseArea {
                                    id: backGrpMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: playlistPanel.expandedGroupName = ""
                                }
                            }

                            Rectangle {
                                Layout.preferredWidth: 50
                                Layout.preferredHeight: 50
                                radius: 8
                                color: "#0F172A"; clip: true; border.color: "#28FFFFFF"
                                CustomImage {
                                    id: detailCoverImg
                                    anchors.fill: parent
                                    radius: 7
                                    visible: Boolean(playlistPanel.musicLoader && playlistPanel.selectedGroupData && playlistPanel.selectedGroupData.coverFile)
                                    pixmap: (playlistPanel.musicLoader && playlistPanel.selectedGroupData && playlistPanel.selectedGroupData.coverFile)
                                            ? playlistPanel.musicLoader.getAlbumArt(playlistPanel.selectedGroupData.coverFile)
                                            : emptyArtHolder.pixmap
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2
                                Text {
                                    Layout.fillWidth: true
                                    text: playlistPanel.selectedGroupData ? playlistPanel.selectedGroupData.name : ""
                                    color: playlistPanel.fgPrimary; font.family: "Segoe UI"; font.pixelSize: 13; font.bold: true; elide: Text.ElideRight
                                }
                                Text {
                                    text: playlistPanel.selectedGroupData
                                          ? (playlistPanel.selectedGroupData.count + (playlistPanel.selectedGroupData.count === 1 ? " track" : " tracks"))
                                          : ""
                                    color: playlistPanel.fgMuted; font.family: "Cascadia Mono"; font.pixelSize: 10
                                }
                            }

                            Rectangle {
                                Layout.preferredHeight: 28
                                Layout.preferredWidth: playAllRow.implicitWidth + 16
                                radius: 9
                                color: playlistPanel.accentCol
                                Row {
                                    id: playAllRow; anchors.centerIn: parent; spacing: 5
                                    AppIcon { anchors.verticalCenter: parent.verticalCenter; name: "play"; size: 10; color: playlistPanel.activeTextCol }
                                    Text { anchors.verticalCenter: parent.verticalCenter; text: "Play"; color: playlistPanel.activeTextCol; font.family: "Segoe UI"; font.pixelSize: 11; font.bold: true }
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: if (musicLoader && playlistPanel.selectedGroupData) musicLoader.playGroup(playlistPanel.selectedGroupData.trackIndices)
                                }
                            }
                        }
                    }

                    // Tracklist inside selected Album / Artist
                    ListView {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: 4
                        model: playlistPanel.selectedGroupData ? playlistPanel.selectedGroupData.trackIndices : []

                        delegate: Rectangle {
                            required property int modelData
                            required property int index
                            readonly property string trackFile: (musicLoader && modelData >= 0 && modelData < musicLoader.playlist.length)
                                                                ? musicLoader.playlist[modelData] : ""
                            readonly property bool isCur: (musicLoader && modelData === musicLoader.currentIndex)
                            width: ListView.view.width
                            height: 44
                            radius: 8
                            color: isCur
                                   ? Qt.rgba(playlistPanel.accentCol.r, playlistPanel.accentCol.g, playlistPanel.accentCol.b, 0.20)
                                   : (dtTrackMa.containsMouse ? playlistPanel.rowHover : playlistPanel.rowFill)
                            border.color: isCur ? playlistPanel.accentCol : playlistPanel.cardBorder
                            border.width: 1

                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 10
                                Text {
                                    Layout.preferredWidth: 18
                                    text: isCur ? "▶" : (index + 1).toString()
                                    color: isCur ? playlistPanel.accentCol : playlistPanel.fgMuted
                                    font.family: "Cascadia Mono"; font.pixelSize: 10; font.bold: true
                                    horizontalAlignment: Text.AlignHCenter
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 1
                                    Text {
                                        Layout.fillWidth: true
                                        text: musicLoader ? musicLoader.getTitle(trackFile) : ""
                                        color: playlistPanel.fgPrimary; font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Medium; elide: Text.ElideRight
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: musicLoader ? musicLoader.getArtist(trackFile) : ""
                                        color: playlistPanel.fgMuted; font.family: "Segoe UI"; font.pixelSize: 10; elide: Text.ElideRight
                                    }
                                }
                            }

                            MouseArea {
                                id: dtTrackMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: if (musicLoader) musicLoader.playAt(modelData)
                            }
                        }
                    }
                }

                // Grouped Library View (Genres - Tab 5)
                ListView {
                    id: groupsListView
                    anchors.fill: parent
                    visible: playlistPanel.activeTab === 5
                    model: playlistPanel.groupsModel
                    spacing: 6
                    cacheBuffer: 1200
                    clip: true

                    delegate: Rectangle {
                        id: groupCard
                        required property var modelData
                        readonly property string q: searchInput.text.trim().toLowerCase()
                        readonly property bool matchesGroup: q === "" || groupCard.modelData.name.toLowerCase().indexOf(q) >= 0
                        readonly property bool isExpanded: playlistPanel.expandedGroupName === groupCard.modelData.name

                        width: groupsListView.width
                        visible: matchesGroup
                        height: visible ? (56 + (isExpanded ? (groupCard.modelData.trackIndices.length * 36 + 8) : 0)) : 0
                        clip: true
                        radius: 10
                        color: isExpanded
                               ? (playlistPanel.isLight ? "#ECE7DC" : "#181e2c")
                               : (grpHover.containsMouse ? playlistPanel.rowHover : playlistPanel.rowFill)
                        border.color: isExpanded ? playlistPanel.accentCol : playlistPanel.cardBorder
                        border.width: 1

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 6

                            // Group Header Row (wrapped in Item so expand MouseArea stays outside RowLayout)
                            Item {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 40

                                MouseArea {
                                    id: grpHover
                                    anchors.fill: parent
                                    anchors.rightMargin: 76
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        playlistPanel.expandedGroupName = groupCard.isExpanded ? "" : groupCard.modelData.name
                                    }
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    spacing: 10

                                    Rectangle {
                                        Layout.preferredWidth: 34
                                        Layout.preferredHeight: 34
                                        radius: 7
                                        color: "#1e293b"
                                        border.color: "#334155"
                                        clip: true
                                        CustomImage {
                                            id: grpCoverImg
                                            anchors.fill: parent
                                            radius: 6
                                            visible: Boolean(playlistPanel.musicLoader && groupCard.modelData && groupCard.modelData.coverFile)
                                            pixmap: (playlistPanel.musicLoader && groupCard.modelData && groupCard.modelData.coverFile)
                                                    ? playlistPanel.musicLoader.getAlbumArt(groupCard.modelData.coverFile)
                                                    : emptyArtHolder.pixmap
                                        }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1
                                        Text {
                                            text: groupCard.modelData.name
                                            color: playlistPanel.fgPrimary
                                            font.pixelSize: 13
                                            font.bold: true
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                        }
                                        Text {
                                            text: groupCard.modelData.count + (groupCard.modelData.count === 1 ? " track" : " tracks")
                                            color: playlistPanel.fgMuted
                                            font.pixelSize: 11
                                        }
                                    }

                                    Rectangle {
                                        Layout.preferredHeight: 24
                                        Layout.preferredWidth: playGrpRow.implicitWidth + 14
                                        radius: 8
                                        color: playGrpArea.containsMouse ? playlistPanel.accentCol : Qt.rgba(playlistPanel.accentCol.r, playlistPanel.accentCol.g, playlistPanel.accentCol.b, 0.16)
                                        border.color: playlistPanel.accentCol
                                        z: 2
                                        Row {
                                            id: playGrpRow
                                            anchors.centerIn: parent
                                            spacing: 4
                                            AppIcon {
                                                anchors.verticalCenter: parent.verticalCenter
                                                name: "play"
                                                size: 9
                                                color: playGrpArea.containsMouse ? playlistPanel.activeTextCol : playlistPanel.accentCol
                                            }
                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: "Play"
                                                color: playGrpArea.containsMouse ? playlistPanel.activeTextCol : playlistPanel.fgPrimary
                                                font.family: "Segoe UI"
                                                font.pixelSize: 10
                                                font.bold: true
                                            }
                                        }
                                        MouseArea {
                                            id: playGrpArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (playlistPanel.musicLoader) playlistPanel.musicLoader.playGroup(groupCard.modelData.trackIndices)
                                            }
                                        }
                                    }
                                }
                            }

                            // Expanded Inner Tracks
                            ColumnLayout {
                                Layout.fillWidth: true
                                visible: groupCard.isExpanded
                                spacing: 4

                                Repeater {
                                    model: groupCard.isExpanded ? groupCard.modelData.trackIndices : []
                                    delegate: Rectangle {
                                        required property int modelData
                                        readonly property string trackFile: (musicLoader && modelData >= 0 && modelData < musicLoader.playlist.length)
                                                                            ? musicLoader.playlist[modelData]
                                                                            : ""
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 32
                                        radius: 6
                                        color: (musicLoader && modelData === musicLoader.currentIndex)
                                               ? Qt.rgba(playlistPanel.accentCol.r, playlistPanel.accentCol.g, playlistPanel.accentCol.b, 0.20)
                                               : (subArea.containsMouse ? playlistPanel.rowHover : (playlistPanel.isLight ? "#80DFD8CA" : "#0e1522"))

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 8
                                            anchors.rightMargin: 8
                                            spacing: 8
                                            Item {
                                                Layout.preferredWidth: 12
                                                Layout.preferredHeight: 12
                                                AppIcon {
                                                    anchors.centerIn: parent
                                                    visible: musicLoader && modelData === musicLoader.currentIndex
                                                    name: "play"
                                                    size: 9
                                                    color: playlistPanel.accentCol
                                                }
                                                Rectangle {
                                                    anchors.centerIn: parent
                                                    visible: !(musicLoader && modelData === musicLoader.currentIndex)
                                                    width: 4; height: 4; radius: 2
                                                    color: "#64748B"
                                                }
                                            }
                                            Text {
                                                text: musicLoader ? musicLoader.getTitle(trackFile) : ""
                                                color: playlistPanel.fgPrimary
                                                font.pixelSize: 11
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }
                                            Text {
                                                text: musicLoader ? musicLoader.getArtist(trackFile) : ""
                                                color: playlistPanel.fgMuted
                                                font.pixelSize: 10
                                                elide: Text.ElideRight
                                                Layout.maximumWidth: 110
                                            }
                                        }

                                        MouseArea {
                                            id: subArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (musicLoader) musicLoader.playAt(modelData)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // ================= 4. Drag & Drop Area for Files and Folders =================
        DropArea {
            id: playlistDropArea
            anchors.fill: parent
            onEntered: (drag) => {
                if (!drag.hasUrls) drag.accepted = false
            }
            onDropped: (drop) => {
                if (drop.hasUrls) {
                    musicLoader.addDroppedUrls(drop.urls)
                    drop.acceptProposedAction()
                }
            }
        }

        // Visual Drag & Drop Overlay
        Rectangle {
            anchors.fill: parent
            z: 95
            visible: playlistDropArea.containsDrag && playlistPanel.draggedIndex < 0
            color: playlistPanel.isLight ? "#F0F4EFE4" : "#f0080b12"
            border.color: playlistPanel.accentCol
            border.width: 2
            radius: 8

            ColumnLayout {
                anchors.centerIn: parent
                spacing: 10

                AppIcon {
                    name: "folderPlus"
                    size: 40
                    color: playlistPanel.accentCol
                    Layout.alignment: Qt.AlignHCenter
                }

                Text {
                    text: "Drop Audio Files or Folders Here"
                    color: playlistPanel.fgPrimary
                    font.pixelSize: 16
                    font.bold: true
                    Layout.alignment: Qt.AlignHCenter
                }

                Text {
                    text: "Supports MP3, WAV, FLAC, M4A, AAC, OGG\nFolders will be scanned recursively"
                    color: playlistPanel.accentCol
                    font.pixelSize: 11
                    horizontalAlignment: Text.AlignHCenter
                    Layout.alignment: Qt.AlignHCenter
                }
            }
        }

        // ================= 5. Drag-to-Reorder Floating Ghost Card =================
        Rectangle {
            id: dragProxy
            width: listView.width - 20
            height: 48
            radius: 8
            color: "#eb111827"
            border.color: playlistPanel.accentCol
            border.width: 2
            visible: false
            z: 180
            property string title: ""
            property string artist: ""

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 8

                AppIcon { name: "dragHandle"; size: 14; color: playlistPanel.accentCol }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    Text {
                        text: dragProxy.title
                        color: "white"
                        font.pixelSize: 12
                        font.bold: true
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                    Text {
                        text: dragProxy.artist
                        color: "#94a3b8"
                        font.pixelSize: 10
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
            }

            Drag.active: playlistPanel.draggedIndex >= 0
            Drag.keys: ["playlist-item-reorder"]
        }

        // ================= 6. Right-Click Context Menu =================
        Rectangle {
            id: contextMenu
            width: 195
            height: contextCol.implicitHeight + 16
            radius: 10
            color: "#f50c1018"
            border.color: "#28364f"
            border.width: 1
            visible: opacity > 0.01
            opacity: 0.0
            z: 200

            property int targetIndex: -1
            property string targetFile: ""

            Behavior on opacity { NumberAnimation { duration: 120 } }

            function showAt(mx, my, idx, file) {
                targetIndex = idx
                targetFile = file
                x = Math.max(10, Math.min(playlistPanel.width - width - 10, mx))
                y = Math.max(10, Math.min(playlistPanel.height - height - 10, my))
                opacity = 1.0
            }

            function hide() {
                opacity = 0.0
                targetIndex = -1
                targetFile = ""
            }

            ColumnLayout {
                id: contextCol
                anchors.fill: parent
                anchors.margins: 8
                spacing: 2

                // Play Now
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 26
                    radius: 5
                    color: playArea.containsMouse ? "#25ffffff" : "transparent"
                    RowLayout {
                        anchors.fill: parent; anchors.margins: 6; spacing: 8
                        AppIcon { name: "play"; size: 11; color: playlistPanel.accentCol }
                        Text { text: "Play Now"; color: "white"; font.pixelSize: 11; Layout.fillWidth: true }
                    }
                    MouseArea {
                        id: playArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (musicLoader && contextMenu.targetIndex >= 0) musicLoader.playAt(contextMenu.targetIndex)
                            contextMenu.hide()
                        }
                    }
                }

                // Play Next (Queue Next — Spotify / Apple Music style)
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 26
                    radius: 5
                    color: playNextArea.containsMouse ? "#25ffffff" : "transparent"
                    RowLayout {
                        anchors.fill: parent; anchors.margins: 6; spacing: 8
                        AppIcon { name: "next"; size: 11; color: playlistPanel.accentCol }
                        Text { text: "Play Next"; color: "white"; font.pixelSize: 11; Layout.fillWidth: true }
                    }
                    MouseArea {
                        id: playNextArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (musicLoader && contextMenu.targetIndex >= 0) musicLoader.playNext(contextMenu.targetIndex)
                            contextMenu.hide()
                        }
                    }
                }

                Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: "#18ffffff" }

                // Move to Top
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 26
                    radius: 5
                    color: topArea.containsMouse ? "#25ffffff" : "transparent"
                    RowLayout {
                        anchors.fill: parent; anchors.margins: 6; spacing: 8
                        AppIcon { name: "chevronUp"; size: 11; color: "#CBD5E1" }
                        Text { text: "Move to Top"; color: "white"; font.pixelSize: 11; Layout.fillWidth: true }
                    }
                    MouseArea {
                        id: topArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (musicLoader && contextMenu.targetIndex >= 0) musicLoader.moveToTop(contextMenu.targetIndex)
                            contextMenu.hide()
                        }
                    }
                }

                // Move to Bottom
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 26
                    radius: 5
                    color: btmArea.containsMouse ? "#25ffffff" : "transparent"
                    RowLayout {
                        anchors.fill: parent; anchors.margins: 6; spacing: 8
                        AppIcon { name: "chevronDown"; size: 11; color: "#CBD5E1" }
                        Text { text: "Move to Bottom"; color: "white"; font.pixelSize: 11; Layout.fillWidth: true }
                    }
                    MouseArea {
                        id: btmArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (musicLoader && contextMenu.targetIndex >= 0) musicLoader.moveToBottom(contextMenu.targetIndex)
                            contextMenu.hide()
                        }
                    }
                }

                Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: "#18ffffff" }

                // Toggle Favorite
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 26
                    radius: 5
                    color: favCtxArea.containsMouse ? "#25ffffff" : "transparent"
                    RowLayout {
                        anchors.fill: parent; anchors.margins: 6; spacing: 8
                        AppIcon {
                            name: (musicLoader && contextMenu.targetFile !== "" && musicLoader.isFavorite(contextMenu.targetFile)) ? "heart" : "heartFilled"
                            size: 11
                            color: "#FB7185"
                        }
                        Text {
                            text: (musicLoader && contextMenu.targetFile !== "" && musicLoader.isFavorite(contextMenu.targetFile)) ? "Remove from Favorites" : "Add to Favorites"
                            color: "white"; font.pixelSize: 11; Layout.fillWidth: true
                        }
                    }
                    MouseArea {
                        id: favCtxArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (musicLoader && contextMenu.targetFile !== "") musicLoader.toggleFavorite(contextMenu.targetFile)
                            contextMenu.hide()
                        }
                    }
                }

                // Open File Location
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 26
                    radius: 5
                    color: locCtxArea.containsMouse ? "#25ffffff" : "transparent"
                    RowLayout {
                        anchors.fill: parent; anchors.margins: 6; spacing: 8
                        AppIcon { name: "folder"; size: 11; color: "#CBD5E1" }
                        Text { text: "Open File Location"; color: "white"; font.pixelSize: 11; Layout.fillWidth: true }
                    }
                    MouseArea {
                        id: locCtxArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (contextMenu.targetFile !== "" && musicLoader) {
                                musicLoader.openFileLocation(contextMenu.targetFile)
                            }
                            contextMenu.hide()
                        }
                    }
                }

                Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: "#18ffffff" }

                // Remove from Playlist
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 26
                    radius: 5
                    color: delCtxArea.containsMouse ? "#30ff4757" : "transparent"
                    RowLayout {
                        anchors.fill: parent; anchors.margins: 6; spacing: 8
                        AppIcon { name: "trash"; size: 11; color: "#FB7185" }
                        Text { text: "Remove from Playlist"; color: "#ff4757"; font.pixelSize: 11; Layout.fillWidth: true }
                    }
                    MouseArea {
                        id: delCtxArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (musicLoader && contextMenu.targetIndex >= 0) musicLoader.removeMusicAt(contextMenu.targetIndex)
                            contextMenu.hide()
                        }
                    }
                }
            }
        }
    }

    // Dialogs for Adding Files and Folders directly from Playlist Window
    FolderDialog {
        id: playlistFolderDialog
        title: "Select Folder to Add to Playlist"
        onAccepted: {
            if (musicLoader) musicLoader.addMusicFolder(selectedFolder)
        }
    }

    FileDialog {
        id: playlistFileDialog
        title: "Select Audio Files to Add"
        fileMode: FileDialog.OpenFiles
        nameFilters: ["Audio Files (*.mp3 *.wav *.flac *.m4a *.aac *.ogg)", "All Files (*)"]
        onAccepted: {
            for (var i = 0; i < selectedFiles.length; i++) {
                musicLoader.addMusicFile(selectedFiles[i])
            }
        }
    }
}
