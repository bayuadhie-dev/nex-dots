pragma Singleton

import QtQuick
import Quickshell
import qs.services

// Sizes and timing of the notch. Everything else in the shell reads Ink.
Singleton {
    readonly property real pace: Settings.theme.reduceMotion ? 0 : 1

    readonly property QtObject spacing: QtObject {
        readonly property int xs: 4
        readonly property int sm: 8
        readonly property int md: 12
        readonly property int lg: 16
        readonly property int xl: 24
    }
    readonly property QtObject radius: QtObject {
        readonly property int small: 8
        readonly property int medium: 14
    }
    readonly property QtObject font: QtObject {
        readonly property string family: Ink.font
        readonly property string icons: Ink.icons
        readonly property string mono: Ink.mono
        readonly property int small: Ink.small
        readonly property int normal: Ink.normal
        readonly property int large: 16
        readonly property int clock: 20
    }
    readonly property QtObject anim: QtObject {
        readonly property int fast: Ink.fast * pace
        readonly property int medium: 300 * pace
        readonly property int slow: 500 * pace
        readonly property real overshoot: pace ? 1.2 : 0
        readonly property list<real> emphasizedDecel: Ink.glide
        readonly property list<real> emphasizedAccel: Ink.exit
    }
    readonly property QtObject button: QtObject {
        readonly property int size: 40
        readonly property int iconSize: 20
        readonly property int playSizeSmall: 46
        readonly property int playIconSizeSmall: 24
    }
    readonly property QtObject bar: QtObject {
        readonly property int height: 55
        readonly property int padding: 16
        readonly property int gap: 14
        readonly property int radius: 16
        readonly property int floatMargin: 6            // between the notch and the edge of the screen
        readonly property int zone: height + floatMargin
    }
    readonly property QtObject clipboard: QtObject {
        readonly property int rowHeight: 48
    }
    readonly property QtObject system: QtObject {
        readonly property int labelSize: 11
        readonly property int barHeight: 4
        readonly property int graphHeight: 36
        readonly property int graphLine: 2
        readonly property real graphFloor: 0.25         // a calm processor stays a low line
        readonly property real high: 0.8                // from here on it is drawn as a warning
    }
    readonly property QtObject notch: QtObject {
        readonly property int minWidth: 150
        readonly property int maxLabel: 180
        readonly property int infoWidth: 420
        readonly property int expandedWidth: 660
        readonly property int drop: 420
        readonly property int expandedRadius: 16
        readonly property int hoverDwell: 260           // ms the pointer rests before it opens
        readonly property int dropletReach: 58
        readonly property int dropletRadius: 19
        readonly property int dropletHold: 900
        readonly property int notifyHold: 2600
        readonly property int messageLife: 7000
        readonly property int messageRush: 2800         // when others are waiting
        readonly property real glowSpread: 0.58
        readonly property int glowThickness: 5
    }
}
