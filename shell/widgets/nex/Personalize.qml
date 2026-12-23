import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import qs.services
import qs.theme

// Personalize: wallpaper themes that
// sweep in and follow the time of day, the accent colour, and the lock-screen clock.
GlassCard {
    id: root

    width: 660
    height: column.implicitHeight + 40

    component Heading: LText {        // dot-pixel: mono uppercase section label
        font.family: Ink.mono
        font.pixelSize: 11
        font.letterSpacing: 1.4
        font.capitalization: Font.AllUppercase
        color: Ink.textDim
        Layout.topMargin: 6
    }

    ColumnLayout {
        id: column
        anchors.fill: parent
        anchors.margins: 20
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            LText {
                text: "Personalize"
                font.pixelSize: 22
                font.weight: Font.Bold
                Layout.fillWidth: true
            }
            LButton { icon: "close"; onClicked: Look.personalizeOpen = false }
        }

        // ── Wallpaper themes ─────────────────────────────────────
        Heading { text: "Wallpaper" }

        GridLayout {
            Layout.fillWidth: true
            columns: 3
            columnSpacing: 12
            rowSpacing: 12

            Repeater {
                model: Look.themes
                Item {
                    id: tile
                    required property var modelData
                    readonly property bool on: Look.theme === modelData.key
                    Layout.fillWidth: true
                    Layout.preferredHeight: 148

                    ClippingRectangle {
                        id: thumb
                        width: parent.width
                        height: 116
                        radius: 8
                        color: Ink.field
                        border.width: tile.on ? 3 : 1
                        border.color: tile.on ? Ink.accent : Ink.stroke
                        scale: tileMouse.pressed ? 0.97 : tileMouse.containsMouse ? 1.02 : 1
                        Behavior on scale { NumberAnimation { duration: Ink.fast } }

                        Image {
                            anchors.fill: parent
                            source: "file://" + Look.wallFor(tile.modelData)
                            fillMode: Image.PreserveAspectCrop
                            sourceSize: Qt.size(360, 232)
                            asynchronous: true
                        }
                        // Day/night badge when the theme has two looks
                        Rectangle {
                            visible: tile.modelData.day !== tile.modelData.night
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.margins: 8
                            width: 26; height: 26; radius: 8
                            color: Qt.rgba(0, 0, 0, 0.45)
                            LIcon { anchors.centerIn: parent; name: "contrast"; size: 16 }
                        }
                    }
                    LText {
                        anchors.top: thumb.bottom
                        anchors.topMargin: 8
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: tile.modelData.name
                        font.pixelSize: 13
                        font.weight: tile.on ? Font.DemiBold : Font.Normal
                        color: tile.on ? Ink.text : Ink.textDim
                    }
                    MouseArea {
                        id: tileMouse
                        anchors.fill: thumb
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Look.setTheme(tile.modelData.key)
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 12
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                LText { text: "Dynamic wallpaper"; font.weight: Font.Medium }
                LText { text: "Switches to the night look from 18:00 to 06:00"; color: Ink.textDim; font.pixelSize: 12 }
            }
            LSwitch { checked: Look.dynamicWallpaper; onToggled: Look.setDynamic(!Look.dynamicWallpaper) }
        }

        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Ink.stroke }

        // ── Accent ───────────────────────────────────────────────
        // (dot-pixel style is monochrome: no accent picker)
        Heading { text: "Accent color"; visible: false }
        Row {
            visible: false
            spacing: 14
            Repeater {
                model: Look.accents
                Rectangle {
                    required property var modelData
                    readonly property bool on: Look.accentKey === modelData.key
                    width: 36; height: 36; radius: 10
                    color: "transparent"
                    border.width: on ? 2 : 0
                    border.color: Ink.text
                    Rectangle {
                        anchors.centerIn: parent
                        width: 28; height: 28; radius: 8
                        color: parent.modelData.color
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Look.setAccent(parent.modelData.key)
                    }
                }
            }
        }

        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Ink.stroke }

        // ── Lock screen clock ────────────────────────────────────
        Heading { text: "Lock screen clock" }
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Repeater {
                model: Look.lockStyles
                Item {
                    id: ls
                    required property var modelData
                    readonly property bool on: Look.lockStyle === modelData.key
                    Layout.fillWidth: true
                    Layout.preferredHeight: 112

                    ClippingRectangle {
                        id: mini
                        width: parent.width
                        height: 84
                        radius: 7
                        border.width: ls.on ? 3 : 0
                        border.color: Ink.text
                        color: "#050505"           // the lock screen: black with a dot matrix
                        DotGrid { anchors.fill: parent; step: 6; dot: 1; ink: Qt.rgba(1, 1, 1, 0.10) }
                        LockClock {
                            style: ls.modelData.key
                            scaleFactor: 0.17
                            x: centeredLayout ? (mini.width - width) / 2 : 8
                            y: centeredLayout ? 8 : 7
                        }
                    }
                    LText {
                        anchors.top: mini.bottom
                        anchors.topMargin: 6
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: ls.modelData.name
                        font.pixelSize: 12
                        color: ls.on ? Ink.text : Ink.textDim
                        font.weight: ls.on ? Font.DemiBold : Font.Normal
                    }
                    MouseArea {
                        anchors.fill: mini
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Look.setLockStyle(ls.modelData.key)
                    }
                }
            }
        }

        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Ink.stroke }

        RowLayout {
            Layout.fillWidth: true
            LText { text: "24-hour clock"; font.weight: Font.Medium; Layout.fillWidth: true }
            LSwitch { checked: Settings.clock.use24h; onToggled: Settings.clock.use24h = !Settings.clock.use24h }
        }
    }
}
