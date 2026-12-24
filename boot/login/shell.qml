import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Greetd
import Quickshell.Wayland

// The login screen, for greetd. Runs as the user "greeter" in a small Hyprland (hyprland.lua).
// Started in a normal session it is only a look: every password but "no" is right, and nothing starts.
ShellRoot {
    id: root

    property var users: []            // { name, real }
    property int who: 0
    property var sessions: []         // { name, exec, desktop }
    property int which: 0
    readonly property var user: users[who] ?? { name: "", real: "" }
    readonly property var session: sessions[which] ?? { name: "Hyprland", exec: "start-hyprland", desktop: "Hyprland" }

    property string phase: "idle"     // idle, busy, ask (the system wants something more), open
    property var held: null           // the password, until greetd asks for it
    property string prompt: ""
    property bool echo: false
    property string note: ""
    property bool caps: false
    signal typed()
    signal wrong()
    signal clear()

    function submit(text) {
        if (phase === "busy" || phase === "open" || user.name === "") return;
        const more = phase === "ask";
        phase = "busy"; note = ""; prompt = ""; echo = false;
        if (!Greetd.available) { held = text; pretend.restart(); return; }
        if (more) { Greetd.respond(text); return; }
        held = text;
        Greetd.createSession(user.name);
    }
    function refuse(why) {
        held = null; prompt = ""; echo = false;
        phase = "idle"; note = why;
        clear(); wrong();
    }
    function another(n) {
        if (phase === "busy" || phase === "open" || users.length < 2) return;
        if (phase === "ask") Greetd.cancelSession();
        phase = "idle"; prompt = ""; note = ""; echo = false;
        who = (who + n + users.length) % users.length;
        clear();
    }
    function launch() {
        last.setText(user.name + "\n" + session.name + "\n");
        if (!Greetd.available) { Qt.quit(); return; }
        // greetd puts these in a row and gives them to a shell
        const words = session.exec.split(/\s+/).filter(w => w && !/^%[a-zA-Z]$/.test(w)), desk = session.desktop.split(";")[0];
        Greetd.launch([Quickshell.shellPath("session.sh")].concat(words), ["XDG_SESSION_TYPE=wayland", "XDG_CURRENT_DESKTOP=" + desk, "XDG_SESSION_DESKTOP=" + desk], true);
    }

    Connections {
        target: Greetd
        function onAuthMessage(message, error, responseRequired, echoResponse) {
            if (!responseRequired) { root.note = message; return; }
            if (root.held !== null) { const h = root.held; root.held = null; Greetd.respond(h); return; }
            root.prompt = message.replace(/:\s*$/, ""); root.echo = echoResponse; root.phase = "ask";
        }
        function onAuthFailure(message) { Greetd.cancelSession(); root.refuse("That's not it. Try again."); }
        function onError(error) { console.warn("greetd:", error); Greetd.cancelSession(); root.refuse("Couldn't log in: " + error); }
        function onReadyToLaunch() { root.held = null; root.phase = "open"; }
    }
    Timer {
        id: pretend
        interval: 500
        onTriggered: { const no = root.held === "no"; root.held = null; if (no) root.refuse("That's not it. Try again."); else root.phase = "open"; }
    }

    // ── who, and into what ──
    FileView {
        path: "/etc/passwd"
        blockLoading: true
        onLoaded: root.users = text().split("\n").map(l => l.split(":")).filter(f => f.length > 6 && +f[2] >= 1000 && +f[2] < 60000 && !/(nologin|false)$/.test(f[6]))
            .map(f => ({ name: f[0], real: f[4].split(",")[0] || f[0] }))
    }
    Process {
        running: true
        command: ["sh", "-c", "for f in /usr/share/wayland-sessions/*.desktop; do awk -F= '/^\\[/{on=$0==\"[Desktop Entry]\"} on&&$1==\"Name\"{n=$2} on&&$1==\"Exec\"{sub(/^[^=]*=/,\"\");e=$0} on&&$1==\"DesktopNames\"{d=$2} END{if(e)print n\"\\t\"e\"\\t\"(d?d:n)}' \"$f\"; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.sessions = text.trim().split("\n").map(l => l.split("\t")).filter(p => p.length === 3).map(p => ({ name: p[0], exec: p[1], desktop: p[2] }));
                const [u, s] = (last.loaded ? last.text() : "").split("\n");
                root.who = Math.max(0, root.users.findIndex(x => x.name === u));
                root.which = Math.max(0, root.sessions.findIndex(x => x.name === (s || "Hyprland")));
            }
        }
    }
    FileView { id: last; path: (Quickshell.env("XDG_CACHE_HOME") || "/tmp") + "/last-login"; blockLoading: true; printErrors: false }
    Process {
        id: keys
        command: ["hyprctl", "-j", "devices"]
        stdout: StdioCollector { onStreamFinished: try { root.caps = JSON.parse(text).keyboards.some(k => k.capsLock); } catch (e) {} }
    }
    Timer { interval: 500; running: root.phase !== "open"; repeat: true; onTriggered: keys.running = true }
    SystemClock { id: clock; precision: SystemClock.Minutes }
    FontLoader { id: doto; source: "Doto.ttf" }

    // only for trying it out: NEX_LOGIN_TEST=1 qs -p boot/login ipc call login type secret
    IpcHandler {
        target: "login"
        enabled: Quickshell.env("NEX_LOGIN_TEST") === "1"
        function type(text: string): void { root.typedFor(text); }
        function enter(): void { root.enterNow(); }
        function state(): string { return root.phase + "|" + root.prompt + "|" + root.note + "|" + root.user.name + "|" + root.session.name; }
    }
    signal typedFor(string text)
    signal enterNow()

    component Dotted: Text {
        color: "#efefef"
        font.family: doto.name
        font.variableAxes: ({ wght: 900, ROND: 100 })
        renderType: Text.CurveRendering
    }
    component Words: Text { color: "#a3a3a3"; font.family: "Space Grotesk"; font.pixelSize: 17 }
    component Key: Rectangle {
        id: key
        property string text
        signal pressed()
        implicitWidth: label.implicitWidth + 32; implicitHeight: 42; radius: 12
        color: "#0a0a0a"; border.width: activeFocus ? 2 : 1; border.color: activeFocus || hover.hovered ? "#efefef" : "#2b2b2b"
        activeFocusOnTab: true
        Accessible.role: Accessible.Button; Accessible.name: text
        Keys.onReturnPressed: pressed()
        Keys.onEnterPressed: pressed()
        Keys.onSpacePressed: pressed()
        Words { id: label; anchors.centerIn: parent; text: key.text; font.pixelSize: 15; color: "#efefef" }
        HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: key.pressed() }
    }

    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: win
            required property ShellScreen modelData
            readonly property bool main: modelData === (Quickshell.screens.find(s => s.name.startsWith("eDP")) ?? Quickshell.screens[0])
            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "#0a0a0a"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "nex-login"
            WlrLayershell.keyboardFocus: main ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            Loader { anchors.fill: parent; active: win.main; focus: true; sourceComponent: face }
        }
    }

    Component {
        id: face
        FocusScope {
            id: page
            readonly property real k: Math.max(1, height / 1080)       // sizes are for 1080 lines
            readonly property bool open: root.phase === "open"
            focus: true

            ShaderEffect {
                id: ball
                anchors.fill: parent
                property size size: Qt.size(width, height)
                property point middle: Qt.point(width / 2 + shake, height * .4)
                property real shake: 0
                property real radius: height * .19
                property real turn: 0
                property real ring: 1
                property real lit: 1
                property real through: 0
                opacity: 0
                NumberAnimation on opacity { to: 1; duration: 300; easing.type: Easing.OutCubic }
                fragmentShader: "ball.frag.qsb"
                NumberAnimation on turn { from: 0; to: 2 * Math.PI; duration: 24000; loops: Animation.Infinite }
                Behavior on lit { NumberAnimation { duration: 350; easing.type: Easing.OutCubic } }
                NumberAnimation { id: ripple; target: ball; property: "ring"; from: 0; to: 1; duration: 650; easing.type: Easing.OutQuad }
                SequentialAnimation {
                    id: no
                    ScriptAction { script: ball.lit = 0 }
                    NumberAnimation { target: ball; property: "shake"; to: 26; duration: 60 }
                    NumberAnimation { target: ball; property: "shake"; to: -20; duration: 90 }
                    NumberAnimation { target: ball; property: "shake"; to: 12; duration: 90 }
                    NumberAnimation { target: ball; property: "shake"; to: 0; duration: 90 }
                    PauseAnimation { duration: 250 }
                    ScriptAction { script: ball.lit = 1 }
                }
                SequentialAnimation {
                    running: page.open
                    NumberAnimation { target: ball; property: "through"; from: 0; to: 1; duration: 1000; easing.type: Easing.InQuad }
                    ScriptAction { script: root.launch() }
                }
            }
            Connections {
                target: root
                function onWrong() { no.restart(); field.forceActiveFocus(); }
                function onClear() { field.clear(); }
                function onTypedFor(text) { field.text = text; field.textEdited(); }
                function onEnterNow() { field.accepted(); }
                function onPhaseChanged() { if (root.phase === "ask") field.forceActiveFocus(); }
            }

            Item {
                id: words
                anchors.fill: parent
                property bool here: false
                Component.onCompleted: here = true
                opacity: here && !page.open ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 300 } }

                Column {
                    anchors { left: parent.left; top: parent.top; margins: 36 * page.k }
                    Dotted { text: Qt.formatTime(clock.date, "HH:mm"); font.pixelSize: 54 * page.k }
                    Words { text: clock.date.toLocaleDateString(Qt.locale("en_US"), "dddd d MMMM"); font.pixelSize: 17 * page.k }
                }

                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: parent.height * .63
                    spacing: 20 * page.k
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 18
                        Key { visible: root.users.length > 1; text: "‹"; Accessible.name: "Previous user"; anchors.verticalCenter: parent.verticalCenter; onPressed: { root.another(-1); field.forceActiveFocus(); } }
                        Dotted { text: root.user.real; font.pixelSize: 44 * page.k; font.capitalization: Font.AllUppercase }
                        Key { visible: root.users.length > 1; text: "›"; Accessible.name: "Next user"; anchors.verticalCenter: parent.verticalCenter; onPressed: { root.another(1); field.forceActiveFocus(); } }
                    }
                    Rectangle {
                        id: box
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 400 * page.k; height: 58 * page.k; radius: 16 * page.k
                        color: "#131313"; border.width: 1; border.color: field.activeFocus ? "#6a6a6a" : "#2b2b2b"
                        clip: true
                        Words {
                            anchors.centerIn: parent
                            visible: field.length === 0
                            text: root.phase === "busy" ? "One moment" : root.prompt || "Password"
                            font.pixelSize: 17 * page.k
                        }
                        TextInput {
                            id: field
                            anchors.fill: parent
                            anchors.margins: 14 * page.k
                            focus: true
                            activeFocusOnTab: true
                            readOnly: root.phase === "busy" || root.phase === "open"
                            echoMode: root.echo ? TextInput.Normal : TextInput.Password
                            inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                            color: root.echo ? "#efefef" : "transparent"
                            selectionColor: "transparent"; selectedTextColor: color
                            cursorDelegate: Item {}
                            horizontalAlignment: TextInput.AlignHCenter; verticalAlignment: TextInput.AlignVCenter
                            font.family: "Space Grotesk"; font.pixelSize: 20 * page.k
                            maximumLength: 512
                            Accessible.name: root.prompt || "Password"
                            onTextEdited: { root.note = ""; ripple.restart(); }
                            onAccepted: { const t = text; clear(); root.submit(t); }
                            Keys.onUpPressed: root.another(-1)
                            Keys.onDownPressed: root.another(1)
                            Keys.onEscapePressed: clear()
                        }
                        Row {
                            anchors.centerIn: parent
                            visible: !root.echo
                            spacing: 9 * page.k
                            Repeater {
                                model: Math.min(18, field.length)
                                Rectangle {
                                    width: 11 * page.k; height: width; radius: width / 2; color: "#efefef"
                                    NumberAnimation on scale { from: 0; to: 1; duration: 140; easing.type: Easing.OutCubic }
                                }
                            }
                        }
                    }
                    Words {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: root.note || (root.caps ? "Caps Lock is on" : " ")
                        color: "#efefef"
                        font.pixelSize: 17 * page.k
                    }
                }

                Key {
                    anchors { left: parent.left; bottom: parent.bottom; margins: 36 * page.k }
                    visible: root.sessions.length > 0
                    text: root.session.name
                    Accessible.name: "Desktop: " + root.session.name
                    onPressed: root.which = (root.which + 1) % root.sessions.length
                }
                Row {
                    anchors { right: parent.right; bottom: parent.bottom; margins: 36 * page.k }
                    spacing: 10
                    Repeater {
                        model: [["Sleep", "suspend"], ["Restart", "reboot"], ["Shut down", "poweroff"]]
                        Key { required property var modelData; text: modelData[0]; onPressed: if (Greetd.available) Quickshell.execDetached(["systemctl", modelData[1]]) }
                    }
                }
            }
        }
    }
}
