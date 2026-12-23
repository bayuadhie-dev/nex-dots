import QtQuick
import QtQuick.Layouts
import qs.services
import qs.theme

// Calendar above the clock: big time, then a month grid with today in blue.
GlassCard {
    id: root

    property int monthOffset: 0
    readonly property date today: Time.now
    readonly property date shown: new Date(today.getFullYear(), today.getMonth() + monthOffset, 1)
    readonly property var cells: {
        const first = new Date(shown.getFullYear(), shown.getMonth(), 1);
        const lead = (first.getDay() + 6) % 7;            // weeks start on Monday
        const start = new Date(first.getFullYear(), first.getMonth(), 1 - lead);
        const out = [];
        for (let i = 0; i < 42; i++) {
            const d = new Date(start.getFullYear(), start.getMonth(), start.getDate() + i);
            out.push({
                day: d.getDate(),
                inMonth: d.getMonth() === shown.getMonth(),
                isToday: d.toDateString() === today.toDateString(),
                weekend: d.getDay() === 0 || d.getDay() === 6
            });
        }
        return out;
    }

    width: 340
    height: column.implicitHeight + 32

    WheelHandler {
        onWheel: e => root.monthOffset += e.angleDelta.y > 0 ? -1 : 1
    }

    ColumnLayout {
        id: column
        anchors.fill: parent
        anchors.margins: 16
        spacing: 10

        DotText {
            text: Time.time
            font.pixelSize: 48
        }
        LText {
            text: root.today.toLocaleDateString(Qt.locale("en_US"), "dddd, MMMM d, yyyy")
            color: Ink.textDim
            font.pixelSize: 14
            Layout.topMargin: -8
        }

        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Ink.stroke; Layout.topMargin: 4 }

        RowLayout {
            Layout.fillWidth: true
            LText {
                text: root.shown.toLocaleDateString(Qt.locale("en_US"), "MMMM yyyy")
                font.family: Ink.mono
                font.pixelSize: 12
                font.letterSpacing: 1.6
                font.capitalization: Font.AllUppercase
                Layout.fillWidth: true
            }
            LButton { width: 30; height: 30; icon: "today"; iconSize: 17; visible: root.monthOffset !== 0; onClicked: root.monthOffset = 0 }
            LButton { width: 30; height: 30; icon: "chevron_left"; onClicked: root.monthOffset-- }
            LButton { width: 30; height: 30; icon: "chevron_right"; onClicked: root.monthOffset++ }
        }

        Grid {
            Layout.fillWidth: true
            columns: 7
            spacing: 0

            Repeater {
                model: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
                LText {
                    required property string modelData
                    width: 44; height: 26
                    horizontalAlignment: Text.AlignHCenter
                    text: modelData
                    color: Ink.textFaint
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }
            }

            Repeater {
                model: root.cells
                Item {
                    required property var modelData
                    width: 44; height: 36
                    Rectangle {
                        anchors.centerIn: parent
                        width: 32; height: 32; radius: 10
                        color: modelData.isToday ? Ink.accent : "transparent"
                    }
                    LText {
                        anchors.centerIn: parent
                        text: modelData.day
                        font.pixelSize: 13
                        font.weight: modelData.isToday ? Font.Bold : Font.Normal
                        color: modelData.isToday ? Ink.textOnAccent
                            : !modelData.inMonth ? Ink.textFaint
                            : modelData.weekend ? Ink.textDim : Ink.text
                        opacity: modelData.inMonth ? 1 : 0.55
                    }
                }
            }
        }
    }

    onVisibleChanged: if (visible) monthOffset = 0
}
