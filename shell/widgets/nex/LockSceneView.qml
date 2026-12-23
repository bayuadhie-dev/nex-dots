import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.services
import qs.theme

// Lock screen (dot-pixel): black-washed wallpaper under a dot matrix, the clock top-left,
// laptop telemetry on the right, and you at the bottom (no centre mark: the wallpaper has one).
// Typing (or a click) brings up the password field and softens the wallpaper.
Item {
    id: root

    property bool awake: false
    property bool reveal: false
    property bool failFlash: false
    property bool collapsing: false
    property real intro: 0        // fade in from black when the screen locks
    property real nameT: 0        // name: blur -> sharp, rising
    property real fieldT: 0       // field: rises in after the name, only while awake
    Behavior on fieldT { NumberAnimation { duration: root.awake ? 520 : 260; easing.type: Easing.BezierSpline; easing.bezierCurve: Ink.glide } }

    SequentialAnimation {
        id: introAnim
        NumberAnimation { target: root; property: "intro"; from: 0; to: 1; duration: 700; easing.type: Easing.BezierSpline; easing.bezierCurve: Ink.glide }
    }
    SequentialAnimation {
        id: nameAnim
        PauseAnimation { duration: 260 }
        NumberAnimation { target: root; property: "nameT"; from: 0; to: 1; duration: 620; easing.type: Easing.BezierSpline; easing.bezierCurve: Ink.glide }
    }
    function playIntro() {
        intro = 0; nameT = 0; fieldT = 0; awake = false;
        introAnim.restart(); nameAnim.restart();
    }
    onAwakeChanged: fieldTimer.restart()
    Timer {
        id: fieldTimer
        interval: root.awake ? 90 : 0
        onTriggered: root.fieldT = root.awake ? 1 : 0
    }
    Timer {
        id: failTimer
        interval: 520
        onTriggered: { root.collapsing = false; root.failFlash = false; pass.text = ""; }
    }
    readonly property bool closing: Lock.unlocking
    readonly property string user: Quickshell.env("USER") ?? ""

    function wake() {
        awake = true;
        sleepTimer.restart();
        pass.forceActiveFocus();
    }

    // Safety net: never leave the screen locked if the fade-out is skipped
    Timer {
        running: root.closing
        interval: 1200
        onTriggered: if (Lock.unlocking) Lock.finish()
    }

    Timer {
        id: sleepTimer
        interval: 12000
        onTriggered: if (pass.text === "" && !Lock.checking) root.awake = false
    }

    Connections {
        target: Lock
        function onWantedChanged() { root.reveal = false; if (Lock.wanted) root.playIntro(); }
        function onFailedAttempt() {
            root.failFlash = true;
            shake.restart();
            root.collapsing = true;
            failTimer.restart();
            root.wake();
        }
    }

    // ── Backdrop ──────────────────────────────────────────────
    Image {
        id: wall
        anchors.fill: parent
        source: Wallpaper.url(Wallpaper.still)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        visible: false
    }

    MultiEffect {
        anchors.fill: parent
        source: wall
        blurEnabled: true
        blurMax: 64
        blur: Math.min(1, (root.awake ? 1 : 0.7) + (1 - root.intro) * 0.75)
        saturation: 0
        Behavior on blur { NumberAnimation { duration: Ink.slow } }
    }

    // Dot-pixel: a neutral black wash (darkest at the top where the clock sits) and a faint
    // dot matrix over everything
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            orientation: Gradient.Vertical
            GradientStop { position: 0; color: Qt.rgba(0, 0, 0, 0.86) }
            GradientStop { position: 0.55; color: Qt.rgba(0, 0, 0, 0.8) }
            GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.84) }
        }
    }
    DotGrid {
        anchors.fill: parent
        step: 12
        dot: 1.4
        ink: Qt.rgba(1, 1, 1, 0.06)
    }
    Rectangle {
        anchors.fill: parent
        color: "black"
        opacity: root.awake ? 0.18 : 0
        Behavior on opacity { NumberAnimation { duration: Ink.slow } }
    }

    // ── Everything on top fades away together when unlocking ───
    Item {
        id: content
        anchors.fill: parent
        opacity: root.closing ? 0 : 1
        scale: root.closing ? 1.04 : 1
        Behavior on opacity { NumberAnimation { id: fadeOut; duration: Ink.slow; easing.type: Easing.InCubic } }
        Behavior on scale { NumberAnimation { duration: Ink.slow; easing.type: Easing.InCubic } }

        // Date and clock, in the style picked in Personalize
        LockClock {
            id: clock
            x: centeredLayout ? (parent.width - width) / 2 : 64
            y: centeredLayout ? parent.height * 0.09 : 56
        }

        // Status, top-right: one mono line
        Row {
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.rightMargin: 56
            anchors.topMargin: 26
            spacing: 10
            LIcon {
                name: Wifi.connected ? Wifi.icon : Ethernet.connected ? "settings_ethernet" : "wifi_off"
                size: 18
                anchors.verticalCenter: parent.verticalCenter
            }
            LLabel {
                text: Wifi.connected ? Wifi.ssid : Ethernet.connected ? "Ethernet" : "Offline"
                color: Ink.text
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        // Telemetry: instruments scattered around the screen (see LockTelemetry)
        LockTelemetry {
            anchors.fill: parent
            visible: parent.width > 1100
            opacity: root.intro * (root.awake ? 0.45 : 1)
            Behavior on opacity { NumberAnimation { duration: Ink.slow } }
        }

        // Now playing, bottom-left
        Rectangle {
            visible: Media.active
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.leftMargin: 40
            anchors.bottomMargin: 40
            width: mediaRow.implicitWidth + 20
            height: 56
            radius: 10
            color: Qt.rgba(0.05, 0.05, 0.05, 0.85)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.16)

            Row {
                id: mediaRow
                anchors.left: parent.left
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10
                ClippingRectangle {
                    width: 40; height: 40; radius: 6
                    color: Ink.field
                    Image { anchors.fill: parent; source: Media.artUrl; fillMode: Image.PreserveAspectCrop; sourceSize: Qt.size(80, 80) }
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    LText { text: Media.title; width: Math.min(implicitWidth, 240); font.weight: Font.DemiBold; font.pixelSize: 13 }
                    LLabel { text: Media.artist; width: Math.min(implicitWidth, 240); font.pixelSize: 10 }
                }
                LButton { icon: "skip_previous"; filled: true; anchors.verticalCenter: parent.verticalCenter; onClicked: Media.previous() }
                LButton { icon: Media.playing ? "pause" : "play_arrow"; filled: true; anchors.verticalCenter: parent.verticalCenter; onClicked: Media.togglePlaying() }
                LButton { icon: "skip_next"; filled: true; anchors.verticalCenter: parent.verticalCenter; onClicked: Media.next() }
            }
        }

        // You, and the password field. Name comes in from a blur, the field rises in
        // after it; every keystroke pops a dot, checking ripples them, a wrong
        // password turns them red, shakes the field and lets them fall away.
        Column {
            id: who
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: root.awake ? 84 : 60
            spacing: 18
            Behavior on anchors.bottomMargin { NumberAnimation { duration: Ink.slow; easing.type: Easing.BezierSpline; easing.bezierCurve: Ink.glide } }

            Row {
                id: nameRow
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 12
                opacity: root.nameT
                transform: Translate { y: (1 - root.nameT) * 18 }
                layer.enabled: root.nameT < 1
                layer.effect: MultiEffect { blurEnabled: true; blurMax: 40; blur: 1 - root.nameT }

                ClippingRectangle {
                    width: 40; height: 40; radius: 8
                    anchors.verticalCenter: parent.verticalCenter
                    color: "transparent"
                    Rectangle {
                        anchors.fill: parent
                        visible: face.status !== Image.Ready
                        color: Qt.rgba(1, 1, 1, 0.92)
                        LText { anchors.centerIn: parent; text: root.user.charAt(0).toUpperCase(); font.pixelSize: 18; font.weight: Font.Bold; color: Ink.textOnAccent }
                    }
                    Image {
                        id: face
                        anchors.fill: parent
                        source: "file://" + Quickshell.env("HOME") + "/.face"
                        fillMode: Image.PreserveAspectCrop
                        sourceSize: Qt.size(80, 80)
                        asynchronous: true
                    }
                }
                LText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.user
                    font.pixelSize: 21
                    font.weight: Font.DemiBold
                    elide: Text.ElideNone
                }
            }

            Row {
                id: fieldRow
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 10
                opacity: root.fieldT
                transform: Translate { y: (1 - root.fieldT) * 26 }
                layer.enabled: root.fieldT < 1
                layer.effect: MultiEffect { blurEnabled: true; blurMax: 40; blur: 1 - root.fieldT }

                Rectangle {
                    id: field
                    width: 320; height: 50
                    radius: 8
                    color: Qt.rgba(0.04, 0.04, 0.04, 0.9)
                    border.width: 1
                    border.color: root.failFlash ? Qt.rgba(1, 0.45, 0.42, 0.95) : Qt.rgba(1, 1, 1, pass.activeFocus ? 0.40 : 0.22)
                    Behavior on border.color { ColorAnimation { duration: Ink.fast } }

                    SequentialAnimation on x {
                        id: shake
                        running: false
                        NumberAnimation { to: -14; duration: 55 }
                        NumberAnimation { to: 12; duration: 65 }
                        NumberAnimation { to: -8; duration: 65 }
                        NumberAnimation { to: 5; duration: 60 }
                        NumberAnimation { to: 0; duration: 60 }
                    }

                    // The real input stays invisible; the dots below draw what you type
                    TextInput {
                        id: pass
                        anchors.fill: parent
                        anchors.leftMargin: 22
                        anchors.rightMargin: 50
                        verticalAlignment: TextInput.AlignVCenter
                        echoMode: TextInput.Password
                        color: "transparent"
                        selectionColor: "transparent"
                        selectedTextColor: "transparent"
                        cursorVisible: false
                        cursorDelegate: Item {}
                        font.family: Ink.font
                        font.pixelSize: 17
                        clip: true
                        focus: true
                        enabled: !Lock.checking && !Lock.unlocking
                        onTextChanged: { Lock.typed = text.length; if (text !== "") root.wake(); }
                        onAccepted: if (text !== "") Lock.submit(text)
                        Keys.onEscapePressed: { text = ""; root.awake = false; }
                    }

                    LLabel {
                        visible: pass.text === ""
                        anchors.left: parent.left
                        anchors.leftMargin: 22
                        anchors.verticalCenter: parent.verticalCenter
                        text: Lock.checking ? "Checking…" : "Enter password"
                        color: Qt.rgba(1, 1, 1, 0.55)
                    }

                    // Shown password, when the eye is open
                    LText {
                        visible: root.reveal && pass.text !== ""
                        anchors.left: parent.left
                        anchors.leftMargin: 22
                        anchors.right: eye.left
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        text: pass.text
                        font.pixelSize: 16
                        elide: Text.ElideLeft
                    }

                    // Dots, one per character
                    Row {
                        id: dots
                        visible: !root.reveal
                        anchors.left: parent.left
                        anchors.leftMargin: 22
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8
                        Repeater {
                            model: Math.min(pass.text.length, 18)
                            Rectangle {
                                id: dot
                                required property int index
                                width: 11; height: 11; radius: 5.5
                                color: root.failFlash ? "#ff8a80" : "white"
                                scale: 0
                                Component.onCompleted: popIn.start()
                                NumberAnimation on scale { id: popIn; running: false; from: 0; to: 1; duration: 260; easing.type: Easing.OutBack; easing.overshoot: 2.2 }
                                // checking: a wave runs through the dots
                                SequentialAnimation on y {
                                    running: Lock.checking
                                    loops: Animation.Infinite
                                    alwaysRunToEnd: true
                                    PauseAnimation { duration: dot.index * 70 }
                                    NumberAnimation { from: 0; to: -7; duration: 180; easing.type: Easing.OutQuad }
                                    NumberAnimation { to: 0; duration: 220; easing.type: Easing.InQuad }
                                    PauseAnimation { duration: Math.max(0, 600 - dot.index * 70) }
                                }
                                // wrong password: the dots fall away
                                states: State {
                                    when: root.collapsing
                                    PropertyChanges { target: dot; scale: 0; opacity: 0; y: 14 }
                                }
                                transitions: Transition {
                                    NumberAnimation { properties: "scale,opacity,y"; duration: 260; easing.type: Easing.InBack }
                                }
                            }
                        }
                    }

                    LButton {
                        id: eye
                        width: 36; height: 36
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        icon: root.reveal ? "visibility_off" : "visibility"
                        iconSize: 19
                        tint: Qt.rgba(1, 1, 1, 0.85)
                        onClicked: { root.reveal = !root.reveal; pass.forceActiveFocus(); }
                    }
                }

                // Submit, a square key beside the field
                Rectangle {
                    id: go
                    width: 50; height: 50; radius: 8
                    color: pass.text !== "" ? "white" : Qt.rgba(0.04, 0.04, 0.04, 0.9)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.22)
                    scale: goMouse.pressed ? 0.9 : 1
                    Behavior on color { ColorAnimation { duration: Ink.medium } }
                    Behavior on scale { NumberAnimation { duration: Ink.fast } }
                    LIcon {
                        anchors.centerIn: parent
                        name: Lock.checking ? "progress_activity" : "arrow_forward"
                        size: 22
                        color: pass.text !== "" ? "#0a0a0a" : "white"
                        RotationAnimation on rotation { running: Lock.checking; loops: Animation.Infinite; from: 0; to: 360; duration: 900 }
                    }
                    MouseArea { id: goMouse; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: if (pass.text !== "") Lock.submit(pass.text) }
                }
            }

            LLabel {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Lock.failed ? Lock.message : root.awake ? "" : "Press any key to unlock"
                color: Lock.failed ? "#ff8a80" : Qt.rgba(1, 1, 1, 0.6)
                height: 18
                opacity: Lock.failed || !root.awake ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Ink.medium } }
            }
        }

        // Power, bottom-right
        Row {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.rightMargin: 32
            anchors.bottomMargin: 40
            spacing: 10
            LButton {
                icon: "bedtime"
                base: Qt.rgba(1, 1, 1, 0.12)
                rotation: root.awake ? 0 : -120
                opacity: root.awake ? 1 : 0.55
                Behavior on rotation { NumberAnimation { duration: Ink.slow; easing.type: Easing.OutBack } }
                Behavior on opacity { NumberAnimation { duration: Ink.medium } }
                onClicked: Power.suspend()
            }
        }
    }

    // Fade in from black when the lock appears
    Rectangle {
        anchors.fill: parent
        color: "black"
        opacity: 1 - root.intro
        visible: opacity > 0.001
    }

    // Unlock: a soft dark blob swells from the middle until the screen is black,
    // then the desktop takes over (and the taskbar rises back in)
    Rectangle {
        id: blob
        anchors.centerIn: parent
        width: 160; height: 160; radius: 80
        visible: root.closing
        scale: 0
        gradient: Gradient {
            orientation: Gradient.Vertical
            GradientStop { position: 0; color: "black" }
            GradientStop { position: 1; color: "black" }
        }
        layer.enabled: true
        layer.effect: MultiEffect { blurEnabled: true; blurMax: 64; blur: 1 }
    }
    NumberAnimation {
        id: blobGrow
        target: blob
        property: "scale"
        from: 0.2
        to: Math.hypot(root.width, root.height) / 160 * 1.6
        duration: 520
        easing.type: Easing.InCubic
        onFinished: Lock.finish()
    }
    onClosingChanged: if (closing) blobGrow.restart()

    // Any key or click wakes the lock screen
    MouseArea {
        anchors.fill: parent
        z: -1
        onClicked: root.wake()
    }
    Keys.onPressed: e => { root.wake(); }

    Component.onCompleted: { playIntro(); pass.forceActiveFocus(); }
}
