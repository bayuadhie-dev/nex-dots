pragma Singleton

import QtQuick
import Quickshell

// nex-dots design tokens, dot-pixel style:
// monochrome only (black / white / greys, no colour accent), solid flat surfaces with a hairline
// edge, dot-matrix type (Doto) for numbers and titles, mono labels, thin icons.
// (Names still say Ink*: the layout and components are unchanged, only the look.)
Singleton {
    // Light or dark shell, following the Control Center's Dark mode tile
    readonly property bool dark: Look.windowsDark

    // A see-through tint for hovers, fields and lines: white on the dark shell,
    // graphite on the light one
    function tint(a) { return dark ? Qt.rgba(1, 1, 1, a) : Qt.rgba(0, 0, 0, a * 0.8); }

    // Shell surfaces (taskbar, cards, Index)
    // (the names say glass; the surfaces are solid now: near-black / paper-white)
    readonly property color glass: dark ? Qt.rgba(0.035, 0.035, 0.035, 0.96) : Qt.rgba(0.96, 0.96, 0.955, 0.97)
    readonly property color glassStrong: dark ? Qt.rgba(0.055, 0.055, 0.055, 0.985) : Qt.rgba(0.985, 0.985, 0.98, 0.99)
    readonly property color panel: dark ? Qt.rgba(0.09, 0.09, 0.09, 0.97) : Qt.rgba(0.93, 0.93, 0.925, 0.97)
    readonly property color cardHover: dark ? Qt.rgba(0.13, 0.13, 0.13, 1) : Qt.rgba(1, 1, 1, 1)
    readonly property color glassHover: tint(0.08)
    readonly property color glassPress: tint(0.14)
    readonly property color field: tint(0.09)
    readonly property color stroke: dark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.10)
    readonly property color strokeStrong: dark ? Qt.rgba(1, 1, 1, 0.26) : Qt.rgba(0, 0, 0, 0.26)
    readonly property color separator: dark ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(0, 0, 0, 0.18)

    readonly property color text: dark ? "#ffffff" : "#0a0a0a"
    readonly property color textDim: dark ? "#9b9b9b" : "#5c5c5c"
    readonly property color textFaint: dark ? "#626262" : "#9a9a9a"
    readonly property color textInverse: dark ? "#0a0a0a" : "#ffffff"   // on a fill drawn in `text`

    // Monochrome: "on" is the text colour itself (white on the dark shell, black on the light)
    readonly property color accent: text
    readonly property color onAccent: dark ? "#0a0a0a" : "#ffffff"
    readonly property color accentHi: dark ? "#d9d9d9" : "#2e2e2e"
    readonly property color accentDeep: dark ? "#bdbdbd" : "#444444"
    readonly property color textOnAccent: textInverse
    readonly property color danger: "#ff5f57"
    readonly property color good: text                 // monochrome: "good" is just the ink

    // Chip (category pills): selected is white-on-slate like the original
    readonly property color chip: tint(0.10)
    readonly property color chipOn: text
    readonly property color chipOnText: textInverse

    // Geometry
    readonly property int barHeight: 70
    readonly property int barMargin: 12
    readonly property int barRadius: 12
    readonly property int barIcon: 44
    readonly property int cardRadius: 12
    readonly property int panelRadius: 14
    readonly property int pillRadius: 8          // dot-pixel: tight corners, no pills
    readonly property int gap: 10

    // Type
    readonly property string font: "Space Grotesk"   // dot-pixel: technical grotesk body
    readonly property string icons: "Material Symbols Sharp"   // dot-pixel: sharp, thin line icons
    readonly property string dot: "Doto"              // dot-matrix display type (OFL, ~/.local/share/fonts/doto)
    readonly property string mono: "JetBrains Mono"   // small uppercase labels (LLabel)
    readonly property color dotGrid: tint(0.07)       // the faint dot pattern on cards
    readonly property int small: 12
    readonly property int normal: 14
    readonly property int title: 15
    readonly property int large: 18

    // Motion
    readonly property int fast: 140
    readonly property int medium: 260
    readonly property int slow: 420
    readonly property list<real> ease: [0.2, 0, 0, 1, 1, 1]
    readonly property list<real> spring: [0.34, 1.36, 0.64, 1, 1, 1]
    // motion (same curves as hypr/hyprland/animations.lua): arrive on a
    // long silky deceleration, leave fast on an ease-in.
    readonly property list<real> glide: [0.16, 1, 0.3, 1, 1, 1]
    readonly property list<real> pop: [0.34, 1.22, 0.64, 1, 1, 1]
    readonly property list<real> exit: [0.5, 0, 0.75, 0, 1, 1]
    readonly property int enter: 380
    readonly property int leave: 160

    readonly property string logo: Quickshell.shellDir + (dark ? "/assets/logo.svg" : "/assets/logo-dark.svg")

    // Space the taskbar reserves at the bottom of each screen
    readonly property int reserve: barHeight + barMargin * 2
}
