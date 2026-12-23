pragma Singleton

import QtQuick
import Quickshell

// The greys of the notch, which is always dark: it is meant to pass for a hole in the screen
Singleton {
    readonly property color surface: "#0a0a0a"
    readonly property color surfaceContainer: "#151515"
    readonly property color surfaceContainerHigh: "#1c1c1c"
    readonly property color surfaceContainerHighest: "#252525"
    readonly property color textOnSurface: "#f2f2f2"
    readonly property color textOnSurfaceVariant: "#a6a6a6"
    readonly property color outline: "#6c6c6c"
    readonly property color outlineVariant: "#323232"

    readonly property color primary: "#ffffff"
    readonly property color textOnPrimary: "#0a0a0a"
    readonly property color primaryContainer: "#2b2b2b"
    readonly property color textOnPrimaryContainer: textOnSurface
    readonly property color secondary: "#cecece"
    readonly property color secondaryContainer: "#303030"
    readonly property color textOnSecondaryContainer: "#ebebeb"
    readonly property color tertiary: "#bcbcbc"
    readonly property color tertiaryContainer: "#2e2e2e"
    readonly property color textOnTertiaryContainer: "#ebebeb"

    readonly property color errorColor: "#ff6a5f"
    readonly property color textOnError: "#260503"
    readonly property color errorContainer: "#571a16"
    readonly property color textOnErrorContainer: "#ffd9d4"
}
