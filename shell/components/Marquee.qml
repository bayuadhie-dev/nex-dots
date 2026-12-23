import QtQuick
import qs.theme

// Text that sizes its box to itself up to a cap, and scrolls only once it
// genuinely overflows that cap.
//
// Changing the text means the box has to travel, and whatever clips it will
// lag behind for the length of that animation — which is what chops the new
// text in half. So the swap is sequenced instead: the old line fades, the
// width retargets while nothing is painted, and the new line fades in once
// the box is practically there. Small changes skip the dance entirely.
Item {
    id: root

    property string text: ""
    property alias font: label.font
    property color color: Colors.textOnSurface
    property real maxWidth: 180
    // Pixels per second while scrolling.
    property real speed: 28
    property int endPause: 1400
    // How far the box must travel before hiding the text is worth it.
    property real swapThreshold: 10

    // What is actually painted — lags `text` across a resize.
    property string shownText: text
    property real contentOpacity: 1

    readonly property real overflow: Math.max(0, label.implicitWidth - maxWidth)
    readonly property bool scrolling: overflow > 0.5

    implicitWidth: Math.min(maxWidth, label.implicitWidth)
    implicitHeight: label.implicitHeight
    clip: true

    // Measures the incoming line before it is shown, so the decision to
    // sequence or swap outright can be made up front.
    TextMetrics {
        id: incoming
        font: label.font
        text: root.text
    }

    readonly property real targetWidth: Math.min(maxWidth, incoming.advanceWidth)

    onTextChanged: {
        if (shownText === text)
            return;
        if (Math.abs(targetWidth - implicitWidth) < swapThreshold) {
            shownText = text;
            return;
        }
        swap.restart();
    }

    SequentialAnimation {
        id: swap

        NumberAnimation {
            target: root; property: "contentOpacity"; to: 0
            duration: Math.round(Theme.anim.fast * 0.7)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.anim.emphasizedAccel
        }

        ScriptAction { script: root.shownText = root.text }

        // The box is travelling now; by the end of this it is near enough.
        PauseAnimation { duration: Math.round(Theme.anim.medium * 0.55) }

        NumberAnimation {
            target: root; property: "contentOpacity"; to: 1
            duration: Math.round(Theme.anim.medium * 0.6)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.anim.emphasizedDecel
        }

        onFinished: if (root.shownText !== root.text) swap.restart()
    }

    Text {
        id: label
        x: root.place()
        text: root.shownText
        color: root.color
        opacity: root.contentOpacity
        font.family: Theme.font.family
        font.pixelSize: Theme.font.normal
    }

    // Moves only while it can be seen: an endless animation kept redrawing the notch on every
    // screen frame, also behind another face. (One pixel per step was tried and looked choppy.)
    property real at: 0        // ms into the round trip
    readonly property real travel: Math.max(1, overflow / speed * 1000)
    onShownTextChanged: at = 0
    onScrollingChanged: at = 0
    FrameAnimation {
        running: root.scrolling && root.visible && root.contentOpacity > 0
        onTriggered: root.at = (root.at + Math.min(0.1, frameTime) * 1000) % (2 * (root.endPause + root.travel))
    }
    function place() {
        if (!scrolling) return 0;
        const half = endPause + travel, back = at >= half;
        const f = Math.max(0, (at % half - endPause) / travel);
        const e = 0.5 - 0.5 * Math.cos(Math.PI * f);
        return -overflow * (back ? 1 - e : e);
    }
}
