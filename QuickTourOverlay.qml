import QtQuick
import QtQuick.Layouts

Item {
    id: tourRoot
    anchors.fill: parent
    z: 160

    property bool isOpen: false
    property int stepIndex: 0
    property var currentTheme: null

    signal requestClose()
    signal requestTryStepAction(int step)

    visible: opacity > 0.01
    opacity: isOpen ? 1.0 : 0.0
    enabled: isOpen
    Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.InOutQuad } }

    readonly property bool isLight: Boolean(currentTheme && currentTheme.isLight)
    readonly property color accentCol: currentTheme ? currentTheme.accent : "#38bdf8"
    readonly property color brightAccent: isLight ? accentCol : Qt.lighter(accentCol, 1.38)

    readonly property var steps: [
        {
            badge: "BƯỚC 1 / 4 • TƯƠNG TÁC MÂM ĐĨA & BĂNG",
            icon: "vinyl",
            title: "Đĩa Than, Băng Cassette / Băng Cối & Thư Viện Gallery",
            desc: "Bạn có thể nắm đầu kim đĩa kéo thả tới bất kỳ đoạn nhạc nào, chuyển sang đầu Cassette / Băng Cối 10.5\" để tua băng & chọn loại băng DSP, hoặc mở Gallery để xem kệ bìa đĩa & thống kê Gu Nhạc.",
            cta: "Mở Kệ Bìa Đĩa Gallery"
        },
        {
            badge: "BƯỚC 2 / 4 • KARAOKE AI 1 CHẠM",
            icon: "mic",
            title: "Tách Beat AI Mất 100% Giọng & Chạy Chữ",
            desc: "Đang nghe bài nào muốn hát theo? Chỉ cần bấm nút Karaoke ở bảng điều khiển — app dùng DSP Zero-Phase kết hợp Demucs AI tách sạch giọng ca sĩ gốc 100% và chạy chữ sáng từng từ.",
            cta: "Bật Karaoke Thử Ngay"
        },
        {
            badge: "BƯỚC 3 / 4 • TÂM TRẠNG & POSTER",
            icon: "rain",
            title: "Thanh Mood Mưa/Đêm & Tạo Thẻ Câu Hát",
            desc: "Chọn nhanh Mưa hoặc Đêm để bật âm thanh thư giãn kèm hiệu ứng hạt rơi trên nền kính. Thấy câu hát hay? Bấm biểu tượng Máy Ảnh để copy poster gửi bạn bè.",
            cta: "Bật Không Gian Mưa Rơi"
        },
        {
            badge: "BƯỚC 4 / 4 • SÂN KHẤU & LỜI NỔI",
            icon: "maximize",
            title: "Sân Khấu Toàn Màn Hình (F11) & Lời Nổi (Phím G)",
            desc: "Bấm F11 để bật chế độ Sân Khấu Party cực chất, hoặc bấm phím G (Ctrl+Alt+L) để thanh lời hát nổi luôn hiện trên mọi ứng dụng khác kể cả khi bạn đang lướt web hay chơi game.",
            cta: "Mở Sân Khấu (F11)"
        }
    ]

    function open() {
        stepIndex = 0
        isOpen = true
    }

    function close() {
        isOpen = false
    }

    Rectangle {
        anchors.fill: parent
        color: tourRoot.isLight ? "#881E293B" : "#BD04060D"
        MouseArea { anchors.fill: parent; onClicked: tourRoot.close() }
    }

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(parent.width - 36, 540)
        height: Math.min(parent.height - 28, cardCol.implicitHeight + 48)
        clip: true
        radius: 22
        color: tourRoot.isLight ? "#F6F3EC" : "#F50D1426"
        border.color: Qt.rgba(tourRoot.accentCol.r, tourRoot.accentCol.g, tourRoot.accentCol.b, tourRoot.isLight ? 0.65 : 0.58)
        border.width: 1

        MouseArea { anchors.fill: parent; onClicked: {} }

        ColumnLayout {
            id: cardCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 24
            spacing: 14

            RowLayout {
                Layout.fillWidth: true
                Rectangle {
                    Layout.preferredHeight: 22
                    Layout.preferredWidth: stepBadgeTxt.implicitWidth + 14
                    radius: 11
                    color: Qt.rgba(tourRoot.accentCol.r, tourRoot.accentCol.g, tourRoot.accentCol.b, 0.18)
                    border.color: tourRoot.accentCol
                    border.width: 1
                    Text {
                        id: stepBadgeTxt
                        anchors.centerIn: parent
                        text: tourRoot.steps[tourRoot.stepIndex].badge
                        color: tourRoot.brightAccent
                        font.family: "Cascadia Mono"
                        font.pixelSize: 10
                        font.bold: true
                    }
                }
                Item { Layout.fillWidth: true }
                Rectangle {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    radius: 14
                    color: closeTourMa.containsMouse ? "#30EF4444" : (tourRoot.isLight ? "#140F172A" : "#18FFFFFF")
                    AppIcon { anchors.centerIn: parent; name: "close"; size: 12; color: closeTourMa.containsMouse ? "#EF4444" : (tourRoot.isLight ? "#0F172A" : "#F8FAFC") }
                    MouseArea { id: closeTourMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tourRoot.close() }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 14

                Rectangle {
                    Layout.preferredWidth: 52
                    Layout.preferredHeight: 52
                    radius: 16
                    color: Qt.rgba(tourRoot.accentCol.r, tourRoot.accentCol.g, tourRoot.accentCol.b, tourRoot.isLight ? 0.14 : 0.22)
                    border.color: tourRoot.accentCol
                    border.width: 1
                    AppIcon {
                        anchors.centerIn: parent
                        name: tourRoot.steps[tourRoot.stepIndex].icon
                        size: 24
                        color: tourRoot.brightAccent
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: tourRoot.steps[tourRoot.stepIndex].title
                    color: tourRoot.isLight ? "#0F172A" : "#FFFFFF"
                    font.family: "Segoe UI"
                    font.pixelSize: 18
                    font.bold: true
                    wrapMode: Text.WordWrap
                }
            }

            Text {
                Layout.fillWidth: true
                text: tourRoot.steps[tourRoot.stepIndex].desc
                color: tourRoot.isLight ? "#475569" : "#CBD5E1"
                font.family: "Segoe UI"
                font.pixelSize: 13
                lineHeight: 1.35
                wrapMode: Text.WordWrap
            }

            // "Try Now" Action Button for current step
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 36
                radius: 11
                color: tryMa.containsMouse
                       ? Qt.rgba(tourRoot.accentCol.r, tourRoot.accentCol.g, tourRoot.accentCol.b, tourRoot.isLight ? 0.18 : 0.26)
                       : (tourRoot.isLight ? "#100F172A" : "#14FFFFFF")
                border.color: tourRoot.accentCol
                border.width: 1
                RowLayout {
                    anchors.centerIn: parent
                    spacing: 6
                    AppIcon { name: "sparkles"; size: 13; color: tourRoot.brightAccent }
                    Text {
                        text: tourRoot.steps[tourRoot.stepIndex].cta
                        color: tourRoot.isLight ? "#0F172A" : "#F8FAFC"
                        font.family: "Segoe UI"
                        font.pixelSize: 12
                        font.bold: true
                    }
                }
                MouseArea {
                    id: tryMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: tourRoot.requestTryStepAction(tourRoot.stepIndex)
                }
            }

            // Step Progress Dots + Prev/Next Buttons
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 4
                spacing: 8

                Row {
                    spacing: 6
                    Repeater {
                        model: 4
                        Rectangle {
                            required property int index
                            width: index === tourRoot.stepIndex ? 22 : 8
                            height: 8
                            radius: 4
                            color: index === tourRoot.stepIndex ? tourRoot.accentCol : (tourRoot.isLight ? "#CBD5E1" : "#334155")
                            Behavior on width { NumberAnimation { duration: 150 } }
                        }
                    }
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    visible: tourRoot.stepIndex > 0
                    Layout.preferredHeight: 34
                    Layout.preferredWidth: prevTourTxt.implicitWidth + 20
                    radius: 11
                    color: prevTourMa.containsMouse
                           ? (tourRoot.isLight ? "#200F172A" : "#24FFFFFF")
                           : (tourRoot.isLight ? "#100F172A" : "#12FFFFFF")
                    Text { id: prevTourTxt; anchors.centerIn: parent; text: "Quay lại"; color: tourRoot.isLight ? "#334155" : "#CBD5E1"; font.family: "Segoe UI"; font.pixelSize: 12; font.bold: true }
                    MouseArea { id: prevTourMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tourRoot.stepIndex-- }
                }

                Rectangle {
                    Layout.preferredHeight: 34
                    Layout.preferredWidth: nextTourTxt.implicitWidth + 24
                    radius: 11
                    color: tourRoot.brightAccent
                    Text {
                        id: nextTourTxt
                        anchors.centerIn: parent
                        text: tourRoot.stepIndex === 3 ? "Bắt đầu nghe nhạc!" : "Tiếp theo →"
                        color: tourRoot.isLight ? "#FFFFFF" : "#060911"
                        font.family: "Segoe UI"
                        font.pixelSize: 12
                        font.bold: true
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (tourRoot.stepIndex < 3) tourRoot.stepIndex++
                            else tourRoot.close()
                        }
                    }
                }
            }
        }
    }
}
