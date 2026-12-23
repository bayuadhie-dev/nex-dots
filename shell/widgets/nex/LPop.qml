import QtQuick
import qs.theme

// A popup card's entrance and exit. It arrives on a long, soft deceleration
// (rising, growing from its anchor corner with a touch of spring) and leaves
// fast on an ease-in, so closing never feels like waiting.
Item {
    id: pop

    property bool open: false
    property real rise: 14

    opacity: 0
    visible: opacity > 0
    scale: 0.94
    transform: Translate { id: slide; y: pop.rise }

    states: State {
        name: "shown"
        when: pop.open
        PropertyChanges { pop.opacity: 1; pop.scale: 1 }
        PropertyChanges { slide.y: 0 }
    }

    transitions: [
        Transition {
            to: "shown"
            ParallelAnimation {
                NumberAnimation { target: pop; property: "opacity"; duration: Ink.enter * 0.6; easing.type: Easing.BezierSpline; easing.bezierCurve: Ink.glide }
                NumberAnimation { target: pop; property: "scale"; duration: Ink.enter; easing.type: Easing.BezierSpline; easing.bezierCurve: Ink.pop }
                NumberAnimation { target: slide; property: "y"; duration: Ink.enter; easing.type: Easing.BezierSpline; easing.bezierCurve: Ink.glide }
            }
        },
        Transition {
            from: "shown"
            ParallelAnimation {
                NumberAnimation { target: pop; property: "opacity"; duration: Ink.leave; easing.type: Easing.BezierSpline; easing.bezierCurve: Ink.exit }
                NumberAnimation { target: pop; property: "scale"; duration: Ink.leave; easing.type: Easing.BezierSpline; easing.bezierCurve: Ink.exit }
                NumberAnimation { target: slide; property: "y"; duration: Ink.leave; easing.type: Easing.BezierSpline; easing.bezierCurve: Ink.exit }
            }
        }
    ]

    // Swallow clicks so they never reach the close-catcher behind the card
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; z: -1 }
}
