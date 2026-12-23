pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam

// Asks PAM whether the password is right. Drawing is the lock scene's work: it sees
// `unlocking`, plays its farewell and calls finish(), and only then the screen opens.
Singleton {
    id: root

    property bool wanted: false
    property bool unlocking: false
    property int typed: 0
    property bool failed: false
    property string message: ""
    signal failedAttempt()
    readonly property bool checking: gate.active

    property string answer: ""

    function lock() {
        if (wanted) return;
        failed = false; unlocking = false; message = ""; typed = 0;
        GlobalStates.closeAll();
        wanted = true;
    }
    function submit(password) {
        if (checking || unlocking || password === "") return;
        failed = false;
        answer = password;
        if (!gate.start()) no("The lock could not ask for your password.");
    }
    function finish() { unlocking = false; wanted = false; typed = 0; }
    function no(why) { failed = true; message = why; failedAttempt(); }

    PamContext {
        id: gate
        config: "login"
        onResponseRequiredChanged: if (responseRequired) { respond(root.answer); root.answer = ""; }
        onCompleted: result => {
            root.answer = "";
            if (result === PamResult.Success) root.unlocking = true;
            else root.no(result === PamResult.MaxTries ? "Too many tries. Wait a moment." : "Wrong password");
        }
        onError: { root.answer = ""; root.no("The lock could not ask for your password."); }
    }

    IpcHandler {
        target: "lock"
        function lock(): void { root.lock(); }
        function isLocked(): bool { return root.wanted; }
    }
}
