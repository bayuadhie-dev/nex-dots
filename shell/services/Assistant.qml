pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// A small AI command helper, built on the Claude Code CLI already installed
// and logged in on this machine (same auth as this very session — no
// separate API key). It can SUGGEST a shell command in response to a
// natural-language request, shown as a Run/Deny approval card — it never
// executes anything on its own. Tools are explicitly disabled on the CLI
// call (--tools ""), so Claude itself can't act either; only a human click
// on "Run" ever shells out.
Singleton {
    id: root

    property bool available: false
    property string sessionId: ""

    // {id, role: "user"|"assistant", text, command?, status?: "pending"|"running"|"ran"|"errored"|"denied"}
    property var messages: []
    property bool busy: false
    property string error: ""

    readonly property string systemPrompt:
        "You are a terse Linux desktop assistant living in a Hyprland/Quickshell bar widget popup. " +
        "Answer plainly in plain text, no markdown headings. If — and only if — the best answer to the " +
        "user's request is a shell command to run on their own machine, put EXACTLY ONE command in a " +
        "single fenced code block tagged bash, with nothing else inside the fence, and a short sentence " +
        "outside it explaining what it does. Never assume sudo is available without saying so. Keep replies short."

    function nextId() {
        return Date.now().toString(36) + Math.random().toString(36).slice(2, 6);
    }

    function extractCommand(text) {
        const m = text.match(/```bash\n([\s\S]*?)```/);
        return m ? m[1].trim() : "";
    }

    function send(text) {
        const trimmed = text.trim();
        if (trimmed === "" || busy || !available) return;
        root.error = "";
        root.messages = root.messages.concat([{ id: nextId(), role: "user", text: trimmed }]);
        busy = true;

        const args = ["claude", "-p", trimmed, "--tools", "", "--output-format", "json"];
        if (root.sessionId !== "") args.push("--resume", root.sessionId);
        else args.push("--system-prompt", root.systemPrompt);

        callProc.command = args;
        callProc.running = true;
    }

    function setStatus(id, status) {
        root.messages = root.messages.map(m => m.id === id ? Object.assign({}, m, { status: status }) : m);
    }

    // Only path that ever shells out — and only on an explicit Run click.
    function run(id) {
        const msg = root.messages.find(m => m.id === id);
        if (!msg || msg.command === "" || msg.status !== "pending") return;
        setStatus(id, "running");
        const proc = runner.createObject(root, { msgId: id, command: ["sh", "-c", msg.command] });
        proc.running = true;
    }

    function deny(id) {
        setStatus(id, "denied");
    }

    function clear() {
        root.messages = [];
        root.sessionId = "";
        root.error = "";
    }

    Process {
        id: callProc
        stdout: StdioCollector {
            onStreamFinished: {
                root.busy = false;
                try {
                    const data = JSON.parse(text);
                    if (data.is_error) {
                        root.error = data.result ?? "Claude returned an error";
                        return;
                    }
                    root.sessionId = data.session_id ?? root.sessionId;
                    const reply = data.result ?? "";
                    const command = root.extractCommand(reply);
                    root.messages = root.messages.concat([{
                        id: root.nextId(),
                        role: "assistant",
                        text: reply,
                        command: command,
                        status: command !== "" ? "pending" : ""
                    }]);
                } catch (e) {
                    root.error = "Couldn't parse Claude's response";
                }
            }
        }
        stderr: SplitParser {
            onRead: line => console.warn("assistant:", line)
        }
        onExited: exitCode => {
            root.busy = false;
            if (exitCode !== 0 && root.error === "") root.error = "claude exited with code " + exitCode;
        }
    }

    Component {
        id: runner

        Process {
            property string msgId
            property string output: ""
            stdout: StdioCollector { onStreamFinished: parent.output += text }
            stderr: StdioCollector { onStreamFinished: parent.output += text }
            onExited: exitCode => {
                root.setStatus(msgId, exitCode === 0 ? "ran" : "errored");
                destroy();
            }
        }
    }

    Process {
        id: whichClaude
        command: ["sh", "-c", "command -v claude"]
        onExited: exitCode => root.available = exitCode === 0
    }

    Component.onCompleted: whichClaude.running = true
}
