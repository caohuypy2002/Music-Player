import QtQuick
import QtQuick.Layouts
import CustomImage 1.0

Item {
    id: shareModalRoot
    anchors.fill: parent
    z: 155

    property bool isOpen: false
    property var musicLoader: null
    property var currentTheme: null
    property color albumColor: "#38bdf8"
    property int quoteLineIndex: 0
    property string customQuote: ""
    property string secondaryQuote: ""
    property int cardThemeStyle: 0 // 0: Album Art, 1: Amber Vinyl, 2: Midnight Ocean
    property string statusFeedback: ""

    visible: opacity > 0.01
    opacity: isOpen ? 1.0 : 0.0
    enabled: isOpen
    Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.InOutQuad } }

    readonly property bool isLight: Boolean(currentTheme && currentTheme.isLight)
    readonly property color accentCol: currentTheme ? currentTheme.accent : "#38bdf8"
    readonly property color fgPrimary: isLight ? "#0F172A" : "#F8FAFC"
    readonly property color fgSecondary: isLight ? "#334155" : "#CBD5E1"
    readonly property color fgMuted: isLight ? "#64748B" : "#94A3B8"
    readonly property color pillFill: isLight ? "#120F172A" : "#14FFFFFF"
    readonly property color pillHover: isLight ? "#200F172A" : "#24FFFFFF"
    readonly property color pillBorder: isLight ? "#240F172A" : "#28FFFFFF"
    readonly property color activeTextCol: isLight ? "#FFFFFF" : "#060911"
    readonly property var lyricLines: (musicLoader && musicLoader.parsedLyrics) ? musicLoader.parsedLyrics : []

    CustomImage {
        id: emptyPosterArt
        visible: false
        width: 0
        height: 0
    }

    function pickBestDefaultLine(preferredQuote, preferredNext) {
        var q1 = (preferredQuote || "").trim()
        var q2 = (preferredNext || "").trim()
        if (q1.length > 0 && q1.indexOf("(Instrumental") < 0 && q1.indexOf("(Intro") < 0) {
            customQuote = q1
            secondaryQuote = q2
            return
        }
        var lines = lyricLines
        var start = (musicLoader && musicLoader.currentLyricIndex >= 0) ? musicLoader.currentLyricIndex : 0
        for (var i = 0; i < lines.length; ++i) {
            var idx = (start + i) % lines.length
            var t = (lines[idx].text || "").trim()
            if (t.length > 0 && !lines[idx].isInstrumental && t.indexOf("(") !== 0) {
                quoteLineIndex = idx
                customQuote = t
                secondaryQuote = (idx + 1 < lines.length && !lines[idx + 1].isInstrumental) ? (lines[idx + 1].text || "") : ""
                return
            }
        }
        customQuote = (musicLoader && musicLoader.currentTitle) ? musicLoader.currentTitle : "AURALIS Studio Sound"
        secondaryQuote = ""
    }

    function openWithQuote(preferredQuote, preferredNext) {
        statusFeedback = ""
        pickBestDefaultLine(preferredQuote, preferredNext)
        isOpen = true
    }

    function stepQuote(delta) {
        var lines = lyricLines
        if (!lines || lines.length === 0) return
        for (var k = 1; k <= lines.length; ++k) {
            var nextIdx = (quoteLineIndex + delta * k + lines.length * 4) % lines.length
            var t = (lines[nextIdx].text || "").trim()
            if (t.length > 0 && !lines[nextIdx].isInstrumental) {
                quoteLineIndex = nextIdx
                customQuote = t
                secondaryQuote = (nextIdx + 1 < lines.length && !lines[nextIdx + 1].isInstrumental) ? (lines[nextIdx + 1].text || "") : ""
                return
            }
        }
    }

    function close() {
        isOpen = false
    }

    // Dim scrim
    Rectangle {
        anchors.fill: parent
        color: shareModalRoot.isLight ? "#5C0F172A" : "#C404060C"
        MouseArea {
            anchors.fill: parent
            onClicked: shareModalRoot.close()
        }
    }

    // Main Modal Container
    Rectangle {
        id: modalFrame
        anchors.centerIn: parent
        width: Math.min(parent.width - 28, 740)
        height: Math.min(parent.height - 28, 520)
        radius: 22
        color: shareModalRoot.isLight ? "#F6F3EC" : "#F20B1120"
        border.color: Qt.rgba(shareModalRoot.accentCol.r, shareModalRoot.accentCol.g, shareModalRoot.accentCol.b, 0.55)
        border.width: 1

        MouseArea { anchors.fill: parent; onClicked: {} }

        RowLayout {
            anchors.fill: parent
            anchors.margins: modalFrame.width < 600 ? 14 : 22
            spacing: modalFrame.width < 600 ? 14 : 22

            // LEFT: Shareable Poster Canvas (scales cleanly inside small windows while exporting 720x912)
            Item {
                readonly property real fitScale: Math.min(
                    1.0,
                    Math.max(0.45, (modalFrame.height - 44) / 456.0),
                    Math.max(0.45, (modalFrame.width * 0.48) / 360.0)
                )
                Layout.preferredWidth: Math.round(360 * fitScale)
                Layout.preferredHeight: Math.round(456 * fitScale)
                Layout.alignment: Qt.AlignVCenter

                Rectangle {
                    id: posterCard
                    width: 360
                    height: 456
                    anchors.centerIn: parent
                    scale: parent.fitScale
                    radius: 22
                    clip: true
                    border.color: "#38FFFFFF"
                    border.width: 1

                    readonly property color topGrad: cardThemeStyle === 1 ? "#451A03"
                                                   : (cardThemeStyle === 2 ? "#0C2D48" : Qt.darker(shareModalRoot.albumColor, 1.55))
                    readonly property color botGrad: cardThemeStyle === 1 ? "#120804"
                                                   : (cardThemeStyle === 2 ? "#050B16" : "#070912")
                    readonly property color badgeTone: cardThemeStyle === 1 ? "#FBBF24"
                                                     : (cardThemeStyle === 2 ? "#38BDF8" : Qt.lighter(shareModalRoot.albumColor, 1.45))

                    gradient: Gradient {
                        GradientStop { position: 0.0; color: posterCard.topGrad }
                        GradientStop { position: 1.0; color: posterCard.botGrad }
                    }

                    // Ambient glow orb inside poster
                    Rectangle {
                        x: -40; y: -40
                        width: 240; height: 240; radius: 120
                        color: posterCard.badgeTone
                        opacity: 0.16
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 24
                        spacing: 16

                        // Header: Album Art + Peeking Vinyl Disc
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 14

                            Item {
                                Layout.preferredWidth: 148
                                Layout.preferredHeight: 116

                                // Peeking vinyl disc behind sleeve
                                Rectangle {
                                    x: 42; y: 4
                                    width: 106; height: 106; radius: 53
                                    color: "#090B10"
                                    border.color: "#38FFFFFF"
                                    border.width: 1
                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: 44; height: 44; radius: 22
                                        color: posterCard.badgeTone
                                        opacity: 0.82
                                    }
                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: 10; height: 10; radius: 5
                                        color: "#090B10"
                                    }
                                }

                                // Crisp Album Cover Sleeve
                                CustomImage {
                                    x: 0; y: 0
                                    width: 116; height: 116
                                    radius: 14
                                    pixmap: shareModalRoot.musicLoader ? shareModalRoot.musicLoader.albumArt : emptyPosterArt.pixmap
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4
                                Text {
                                    text: "LYRIC CARD"
                                    color: posterCard.badgeTone
                                    font.family: "Cascadia Mono"
                                    font.pixelSize: 10
                                    font.bold: true
                                    font.letterSpacing: 1.4
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: (shareModalRoot.musicLoader && shareModalRoot.musicLoader.currentTitle)
                                          ? shareModalRoot.musicLoader.currentTitle : ""
                                    color: "#FFFFFF"
                                    font.family: "Segoe UI"
                                    font.pixelSize: 17
                                    font.bold: true
                                    wrapMode: Text.WordWrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: (shareModalRoot.musicLoader && shareModalRoot.musicLoader.currentArtist)
                                          ? shareModalRoot.musicLoader.currentArtist : ""
                                    color: "#CBD5E1"
                                    font.family: "Segoe UI"
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                }
                            }
                        }

                        // Stylistic Quote Body
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            ColumnLayout {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width
                                spacing: 10

                                Text {
                                    text: "“"
                                    color: posterCard.badgeTone
                                    font.family: "Georgia"
                                    font.pixelSize: 42
                                    font.bold: true
                                    lineHeight: 0.7
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: shareModalRoot.customQuote
                                    color: "#FFFFFF"
                                    font.family: "Segoe UI"
                                    font.pixelSize: shareModalRoot.customQuote.length > 56 ? 20 : 24
                                    font.bold: true
                                    lineHeight: 1.24
                                    wrapMode: Text.WordWrap
                                }

                                Text {
                                    Layout.fillWidth: true
                                    visible: shareModalRoot.secondaryQuote.length > 0
                                    text: shareModalRoot.secondaryQuote
                                    color: "#CBD5E1"
                                    font.family: "Segoe UI"
                                    font.pixelSize: 15
                                    lineHeight: 1.25
                                    wrapMode: Text.WordWrap
                                    opacity: 0.85
                                }
                            }
                        }

                        // Decorative Mini Waveform + AURALIS Signature
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            RowLayout {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 18
                                spacing: 3
                                Repeater {
                                    model: 28
                                    delegate: Rectangle {
                                        required property int index
                                        Layout.fillWidth: true
                                        height: 4 + Math.round(13 * Math.abs(Math.sin(index * 0.65 + 0.5)))
                                        radius: 2
                                        color: posterCard.badgeTone
                                        opacity: 0.45 + 0.35 * (index % 3 === 0 ? 1 : 0.4)
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                AppIcon { name: "vinyl"; size: 14; color: posterCard.badgeTone }
                                Text {
                                    text: "AURALIS • STUDIO VINYL PLAYER"
                                    color: "#94A3B8"
                                    font.family: "Cascadia Mono"
                                    font.pixelSize: 10
                                    font.bold: true
                                    Layout.fillWidth: true
                                }
                                Text {
                                    text: (shareModalRoot.musicLoader && shareModalRoot.musicLoader.currentCamelotKey)
                                          ? (shareModalRoot.musicLoader.currentCamelotKey + " · " + Math.round(shareModalRoot.musicLoader.currentBpm) + " BPM")
                                          : "HI-FI"
                                    color: posterCard.badgeTone
                                    font.family: "Cascadia Mono"
                                    font.pixelSize: 9
                                    font.bold: true
                                }
                            }
                        }
                    }
                }
            }

            // RIGHT: Friendly Controls & 1-Click Share Actions
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 14

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: "Chia sẻ Thẻ Câu Hát"
                        color: shareModalRoot.fgPrimary
                        font.family: "Segoe UI"
                        font.pixelSize: 18
                        font.bold: true
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                    Rectangle {
                        Layout.preferredWidth: 30
                        Layout.preferredHeight: 30
                        radius: 15
                        color: xMa.containsMouse ? "#30EF4444" : shareModalRoot.pillFill
                        AppIcon { anchors.centerIn: parent; name: "close"; size: 13; color: shareModalRoot.fgPrimary }
                        MouseArea { id: xMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: shareModalRoot.close() }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: "Chọn câu hát tâm đắc và màu nền, rồi Copy dán thẳng vào Zalo, Messenger hoặc Facebook Story."
                    color: shareModalRoot.fgMuted
                    font.family: "Segoe UI"
                    font.pixelSize: 12
                    wrapMode: Text.WordWrap
                }

                // Quote Picker
                Text { text: "CHỌN CÂU LYRIC"; color: shareModalRoot.fgSecondary; font.family: "Cascadia Mono"; font.pixelSize: 10; font.bold: true }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 34
                        radius: 10
                        color: pQMa.containsMouse ? shareModalRoot.pillHover : shareModalRoot.pillFill
                        border.color: shareModalRoot.pillBorder; border.width: 1
                        Text { anchors.centerIn: parent; text: "◀ Câu trước"; color: shareModalRoot.fgPrimary; font.family: "Segoe UI"; font.pixelSize: 11; font.bold: true }
                        MouseArea { id: pQMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: shareModalRoot.stepQuote(-1) }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 34
                        radius: 10
                        color: nQMa.containsMouse ? shareModalRoot.pillHover : shareModalRoot.pillFill
                        border.color: shareModalRoot.pillBorder; border.width: 1
                        Text { anchors.centerIn: parent; text: "Câu sau ▶"; color: shareModalRoot.fgPrimary; font.family: "Segoe UI"; font.pixelSize: 11; font.bold: true }
                        MouseArea { id: nQMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: shareModalRoot.stepQuote(1) }
                    }
                }

                // Poster Palette Selector
                Text { text: "MÀU SẮC POSTER"; color: shareModalRoot.fgSecondary; font.family: "Cascadia Mono"; font.pixelSize: 10; font.bold: true }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Repeater {
                        model: [
                            { idx: 0, label: "Bìa Đĩa" },
                            { idx: 1, label: "Hổ Phách" },
                            { idx: 2, label: "Đại Dương" }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool active: shareModalRoot.cardThemeStyle === modelData.idx
                            Layout.fillWidth: true
                            Layout.preferredHeight: 32
                            radius: 10
                            color: active ? Qt.rgba(shareModalRoot.accentCol.r, shareModalRoot.accentCol.g, shareModalRoot.accentCol.b, 0.24) : shareModalRoot.pillFill
                            border.color: active ? shareModalRoot.accentCol : shareModalRoot.pillBorder
                            border.width: 1
                            Text {
                                anchors.centerIn: parent
                                text: modelData.label
                                color: active ? shareModalRoot.fgPrimary : shareModalRoot.fgSecondary
                                font.family: "Segoe UI"; font.pixelSize: 11; font.bold: active
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: shareModalRoot.cardThemeStyle = modelData.idx
                            }
                        }
                    }
                }

                Item { Layout.fillHeight: true }

                Text {
                    Layout.fillWidth: true
                    visible: shareModalRoot.statusFeedback.length > 0
                    text: shareModalRoot.statusFeedback
                    color: shareModalRoot.isLight ? "#15803D" : "#4ADE80"
                    font.family: "Segoe UI"
                    font.pixelSize: 11
                    font.bold: true
                    wrapMode: Text.WordWrap
                }

                // Copy Image to Clipboard CTA
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 44
                    radius: 14
                    color: shareModalRoot.accentCol
                    RowLayout {
                        anchors.centerIn: parent
                        spacing: 8
                        AppIcon { name: "copy"; size: 15; color: shareModalRoot.activeTextCol }
                        Text { text: "Copy Ảnh vào Clipboard"; color: shareModalRoot.activeTextCol; font.family: "Segoe UI"; font.pixelSize: 13; font.bold: true }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!shareModalRoot.musicLoader) return
                            var title = shareModalRoot.musicLoader.currentTitle || "AURALIS"
                            var tempPath = shareModalRoot.musicLoader.buildPosterExportPath(title, true)
                            posterCard.grabToImage(function(res) {
                                res.saveToFile(tempPath)
                                if (shareModalRoot.musicLoader.copyImageFileToClipboard(tempPath)) {
                                    shareModalRoot.statusFeedback = "✓ Đã copy Poster! Chỉ cần Ctrl+V để dán gửi bạn bè."
                                }
                            }, Qt.size(720, 912))
                        }
                    }
                }

                // Save PNG File into Exports/
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 40
                    radius: 12
                    color: saveMa.containsMouse ? shareModalRoot.pillHover : shareModalRoot.pillFill
                    border.color: shareModalRoot.pillBorder
                    border.width: 1
                    RowLayout {
                        anchors.centerIn: parent
                        spacing: 8
                        AppIcon { name: "download"; size: 14; color: shareModalRoot.fgPrimary }
                        Text { text: "Lưu Thành File Ảnh (Exports/)"; color: shareModalRoot.fgPrimary; font.family: "Segoe UI"; font.pixelSize: 12; font.bold: true }
                    }
                    MouseArea {
                        id: saveMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!shareModalRoot.musicLoader) return
                            var title = shareModalRoot.musicLoader.currentTitle || "AURALIS"
                            var outPath = shareModalRoot.musicLoader.buildPosterExportPath(title, false)
                            posterCard.grabToImage(function(res) {
                                if (res.saveToFile(outPath)) {
                                    shareModalRoot.statusFeedback = "✓ Đã lưu ảnh chất lượng cao vào Exports/!"
                                }
                            }, Qt.size(720, 912))
                        }
                    }
                }
            }
        }
    }
}
