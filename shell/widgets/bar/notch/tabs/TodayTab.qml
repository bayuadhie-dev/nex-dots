import QtQuick
import QtQuick.Layouts
import qs.services
import qs.theme
import qs.widgets.nex

// Today: the weather and the month, side by side.
RowLayout {
    id: root
    property bool active: false
    spacing: 16

    onActiveChanged: if (active) Weather.refreshIfOld()

    readonly property date now: Time.now
    readonly property var cells: {
        const first = new Date(now.getFullYear(), now.getMonth(), 1);
        const lead = (first.getDay() + 6) % 7;
        const out = [];
        for (let i = 0; i < 42; i++) {
            const d = new Date(now.getFullYear(), now.getMonth(), 1 - lead + i);
            out.push({ day: d.getDate(), inMonth: d.getMonth() === now.getMonth(), isToday: d.toDateString() === now.toDateString() });
        }
        return out;
    }

    // ── Weather ─────────────────────────────────────────
    Rectangle {
        Layout.fillHeight: true
        Layout.preferredWidth: 250
        radius: 18
        color: Ink.field
        border.width: 1
        border.color: Ink.stroke

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 16
            spacing: 6
            visible: Weather.current !== null

            RowLayout {
                spacing: 10
                LIcon {
                    name: Weather.current ? Weather.describe(Weather.current.code, Weather.current.isDay ?? true).icon : "cloud"
                    size: 44
                    filled: true
                    color: Ink.accentHi
                }
                ColumnLayout {
                    spacing: -4
                    LText { text: (Weather.current?.temp ?? "–") + "°"; font.pixelSize: 38; font.weight: Font.Bold }
                    LText { text: Weather.current ? Weather.describe(Weather.current.code).text : ""; color: Ink.textDim; font.pixelSize: 13 }
                }
            }
            LText {
                text: (Weather.place !== "" ? Weather.place + " · " : "") + "feels " + (Weather.current?.feels ?? "–") + "°"
                color: Ink.textDim
                font.pixelSize: 12
                Layout.fillWidth: true
            }
            Item { Layout.fillHeight: true }
            Row {
                spacing: 6
                Repeater {
                    model: Weather.days.slice(1, 5)
                    Rectangle {
                        required property var modelData
                        width: 50; height: 74; radius: 12
                        color: Ink.tint(0.06)
                        Column {
                            anchors.centerIn: parent
                            spacing: 2
                            LText {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: new Date(modelData.date).toLocaleDateString(Qt.locale("en_US"), "ddd")
                                font.pixelSize: 11; color: Ink.textDim
                            }
                            LIcon { anchors.horizontalCenter: parent.horizontalCenter; name: Weather.describe(modelData.code).icon; size: 20; filled: true }
                            LText {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData.max + "° " + modelData.min + "°"
                                font.pixelSize: 11
                            }
                        }
                    }
                }
            }
        }
        LText {
            anchors.centerIn: parent
            visible: Weather.current === null
            text: Weather.enabled ? (Weather.loading ? "Loading weather…" : "No weather yet") : "Weather is off"
            color: Ink.textFaint
        }
    }

    // ── Month ───────────────────────────────────────────
    ColumnLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: 6
        LText {
            text: root.now.toLocaleDateString(Qt.locale("en_US"), "dddd, MMMM d")
            font.pixelSize: 16
            font.weight: Font.Bold
        }
        Grid {
            columns: 7
            Repeater {
                model: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
                LText { required property string modelData; width: 38; height: 22; horizontalAlignment: Text.AlignHCenter; text: modelData; color: Ink.textFaint; font.pixelSize: 11; font.weight: Font.DemiBold }
            }
            Repeater {
                model: root.cells
                Item {
                    required property var modelData
                    width: 38; height: 32
                    Rectangle { anchors.centerIn: parent; width: 28; height: 28; radius: 14; color: modelData.isToday ? Ink.accent : "transparent" }
                    LText {
                        anchors.centerIn: parent
                        text: modelData.day
                        font.pixelSize: 12
                        font.weight: modelData.isToday ? Font.Bold : Font.Normal
                        color: modelData.isToday ? Ink.onAccent : modelData.inMonth ? Ink.text : Ink.textFaint
                        opacity: modelData.inMonth ? 1 : 0.5
                    }
                }
            }
        }
    }
}
