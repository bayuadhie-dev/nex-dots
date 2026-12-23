import QtQuick
import qs.services
import qs.theme

// The lock screen's clock (dot-matrix, Doto) in one of these styles:
// classic (13:45, top-left), stacked (13 over 45), words (thirteen forty-five),
// centered (07/26 above 13:45) and condensed (tall narrow digits).
Item {
    id: root

    property string style: Look.lockStyle
    property real scaleFactor: 1      // < 1 for the small previews in Personalize
    readonly property date now: Time.now
    // Follows "24-hour clock" (Settings.clock.use24h) in every style; in 12-hour mode the
    // digits are 1–12 and AM/PM goes small onto the date line, not into the big clock.
    readonly property bool h24: Time.use24h
    readonly property string hh: Qt.formatDateTime(now, h24 ? "HH" : "h")
    readonly property string ampm: h24 ? "" : Qt.formatDateTime(now, "AP")
    readonly property int hour: h24 ? now.getHours() : (now.getHours() % 12 || 12)
    readonly property string mm: Qt.formatDateTime(now, "mm")
    readonly property string dateLong: now.toLocaleDateString(Qt.locale("en_US"), "dddd, MMMM d")
    readonly property bool centeredLayout: style === "centered" || style === "condensed"

    readonly property var ones: ["", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
        "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen"]
    readonly property var tens: ["", "", "twenty", "thirty", "forty", "fifty"]
    function words(n, minutes) {
        if (n === 0) return minutes ? "o'clock" : "zero";
        if (minutes && n < 10) return "oh-" + ones[n];
        if (n < 20) return ones[n];
        return tens[Math.floor(n / 10)] + (n % 10 ? "-" + ones[n % 10] : "");
    }

    implicitWidth: col.implicitWidth
    implicitHeight: col.implicitHeight

    Column {
        id: col
        spacing: (root.style === "stacked" || root.style === "words" ? -14 : -6) * root.scaleFactor
        anchors.horizontalCenter: root.centeredLayout ? parent.horizontalCenter : undefined

        LText {
            anchors.horizontalCenter: root.centeredLayout ? parent.horizontalCenter : undefined
            text: (root.style === "centered" ? Qt.formatDateTime(root.now, "MM/dd") : root.dateLong) + (root.ampm !== "" ? "  ·  " + root.ampm : "")
            // dot-pixel: the date is a mono label line, spaced out
            font.family: Ink.mono
            font.capitalization: Font.AllUppercase
            font.letterSpacing: 3 * root.scaleFactor
            font.pixelSize: Math.round((root.style === "centered" ? 20 : 16) * root.scaleFactor)
            font.weight: Font.Medium
            color: Qt.rgba(1, 1, 1, 0.7)
            elide: Text.ElideNone
            bottomPadding: (root.style === "stacked" || root.style === "words" ? 12 : 0) * root.scaleFactor
        }

        // classic + centered: one line
        LText {
            visible: root.style === "classic" || root.style === "centered"
            anchors.horizontalCenter: root.centeredLayout ? parent.horizontalCenter : undefined
            text: root.hh + ":" + root.mm
            font.pixelSize: Math.round((root.style === "centered" ? 150 : 124) * root.scaleFactor)
            font.family: Ink.dot
            font.variableAxes: ({ "wght": 800, "ROND": 100 })
            font.letterSpacing: 2 * root.scaleFactor
            color: "white"
            elide: Text.ElideNone
        }

        // stacked: hours over minutes
        Repeater {
            model: root.style === "stacked" ? [root.hh, root.mm] : []
            LText {
                required property string modelData
                text: modelData
                font.pixelSize: Math.round(132 * root.scaleFactor)
                font.family: Ink.dot
                font.variableAxes: ({ "wght": 800, "ROND": 100 })
                font.letterSpacing: 2 * root.scaleFactor
                color: "white"
                elide: Text.ElideNone
            }
        }

        // words: thirteen / forty-five
        Repeater {
            model: root.style === "words" ? [root.words(root.hour, false), root.words(root.now.getMinutes(), true)] : []
            LText {
                required property string modelData
                text: modelData
                font.pixelSize: Math.round(92 * root.scaleFactor)
                font.family: Ink.dot
                font.variableAxes: ({ "wght": 800, "ROND": 100 })
                font.letterSpacing: 1 * root.scaleFactor
                color: "white"
                elide: Text.ElideNone
            }
        }

        // condensed: tall narrow digits
        LText {
            visible: root.style === "condensed"
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.hh + ":" + root.mm
            font.pixelSize: Math.round(190 * root.scaleFactor)
            font.family: Ink.dot                // square dots, heavy: the condensed look
            font.variableAxes: ({ "wght": 900, "ROND": 0 })
            color: "white"
            elide: Text.ElideNone
        }
    }
}
