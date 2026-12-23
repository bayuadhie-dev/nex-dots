import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import qs.components
import qs.services
import qs.theme
import qs.widgets.popups.osd
import qs.widgets.bar.notch.tabs

// The notch: a Dynamic-Island-style surface centred in the bar, where Coucou
// used to sit. It morphs to whatever is happening — a volume/brightness
// nudge, a running focus timer, the live Claude Code session — and expands
// inline into the assistant when clicked. Built on the same Island surface
// as LeftIsland/RightIsland so it reads as one bar.
Pill {
    id: root

    visible: Settings.notch.enabled

    readonly property string screenName: QsWindow.window?.screen?.name ?? ""
    readonly property bool expanded: GlobalStates.assistantOpen && GlobalStates.isOn(screenName)

    // Transient level takeover (volume / brightness), iPhone-style: the notch
    // briefly becomes the OSD, then falls back to whatever it was showing.
    // Driven by Events — the same source the old OSD pill used — so the two
    // can never disagree or both show at once.
    readonly property string levelKind:
        !expanded && (Events.current === "volume" || Events.current === "brightness")
            ? Events.current : ""

    // Priority: a transient nudge wins, then a live Claude session (always
    // ahead of music, by request), then a running timer, then what's
    // playing, and the clock when nothing else is going on.
    readonly property string activity: dragging || justAdded > 0 ? "drop"
        : levelKind !== "" ? "level"
        // live activity: a passing event (charging, a device connecting)
        : Look.flash !== "" ? "flash"
        // A running capture outranks everything below it. Losing a take
        // because the pill was busy telling you about a song is the one
        // mistake here that costs you work you cannot get back.
        : Recorder.recording ? "record"
        : ClaudeWatch.live ? "claude"
        : Pomodoro.running ? "timer"
        : Media.active ? "media"
        : Settings.notch.showClock ? "clock"
        : "claude"

    readonly property bool alive: ClaudeWatch.live || Pomodoro.running || levelKind !== ""

    // Hovering peeks at the info face; clicking commits to the assistant.
    // The pointer has to settle, not just pass through: the notch sits on
    // the route to everything along the top edge, so opening on contact
    // means opening constantly by accident.
    property bool dwelled: false

    Timer {
        id: dwellTimer
        interval: Theme.notch.hoverDwell
        onTriggered: root.dwelled = true
    }

    Connections {
        target: islandHover
        function onHoveredChanged() {
            if (islandHover.hovered && !root.dragging) {
                dwellTimer.restart();
            } else {
                dwellTimer.stop();
                root.dwelled = false;
            }
        }
    }

    // A drag keeps delivering hover to the surface, so without this the
    // dwell fires mid-drag and the panel unfolds under the file you are
    // still holding. Dragging is supposed to widen the pill into a target,
    // not open anything.
    onDraggingChanged: if (dragging) {
        dwellTimer.stop();
        dwelled = false;
    }

    readonly property bool peeking: dwelled && !expanded && !messageOpen
        && levelKind === "" && !dragging && justAdded === 0

    // A message waits here between the drop landing and you dealing with it.
    // The state itself lives in GlobalStates so the panel belongs to one
    // screen rather than appearing on every monitor at once.
    property bool replying: false
    readonly property string messageKey: GlobalStates.notchMessageKey
    readonly property var messageData: GlobalStates.notchMessageData
    readonly property bool messageOpen: messageKey !== ""
        && GlobalStates.notchMessageScreen === screenName
    readonly property bool onFocusedScreen: GlobalStates.focusedScreen() === screenName

    // The panel closed itself only when you clicked something — dismiss,
    // open, or send. With none of those it stayed up indefinitely, so a
    // message you did not act on covered the notch until you did.
    //
    // Hovering it or typing a reply holds it open, and because `running`
    // is a binding, moving the pointer away starts the count again from
    // the top rather than resuming a window that nearly expired while you
    // were reading.
    Timer {
        id: messageLife
        interval: root.messageQueue.length > 0 ? Theme.notch.messageRush
            : Theme.notch.messageLife
        running: root.messageOpen && !root.replying && !islandHover.hovered
        // Closed, not dismissed: a message that timed out while you were
        // away was never read, so it stays in the missed list instead of
        // being quietly marked as seen.
        onTriggered: root.closeMessage()
    }

    // A newer message replaces the one on screen without the panel ever
    // closing, so the timer has to be told — otherwise the second message
    // inherits whatever was left of the first one's window.
    onMessageKeyChanged: if (messageOpen) messageLife.restart()

    function closeMessage() {
        GlobalStates.notchFocus = false;
        GlobalStates.notchMessageKey = "";
        GlobalStates.notchMessageData = null;
        GlobalStates.notchMessageScreen = "";
        replying = false;
        messageBody.reset();
    }

    // Tabs of the opened notch. Badges draw attention without stealing it.
    property int tabIndex: 0
    //
    // Ordered by how often you reach for them, not by when they were
    // written: what is happening now, then what you are carrying, then
    // the machine underneath.
    readonly property var tabs: [
        { icon: "smart_toy", title: "Assistant", badge: false, height: Theme.notch.drop },
        { icon: "music_note", title: "Now playing", badge: Media.playing, height: 380 },
        { icon: "timer", title: "Focus", badge: Pomodoro.running, height: 330 },
        { icon: "checklist", title: "Reminders",
          badge: Reminders.items.some(i => !i.done), height: 330 },
        { icon: "hourglass_top", title: "Screen time", badge: false, height: 300 },
        { icon: "inventory_2", title: "Shelf", badge: Shelf.files.length > 0, height: 340 },
        { icon: "lan", title: "Services", badge: Vpn.connected, height: 210 },
        // Measured rather than guessed: how tall this one is depends on
        // whether there's a repo, how many ports wrapped, and which
        // sensors the machine actually has.
        { icon: "terminal", title: "Dev", badge: DevWatch.ciStatus === "failure",
          height: devTab.implicitHeight + Theme.spacing.lg },
        { icon: "today", title: "Today", badge: false, height: 330 },
        { icon: "tune", title: "Controls", badge: false, height: 300 }
    ]
    // `shownTab` lags `tabIndex`: two different layouts cross-faded just
    // overlap into mush, so the outgoing panel leaves first, the box resizes
    // while nothing is painted, and the incoming one arrives into a box that
    // has already settled. Same sequence the compact faces use.
    property int shownTab: 0
    property real tabOpacity: 1
    readonly property real tabHeight: tabs[shownTab]?.height ?? Theme.notch.drop

    // Panels travel in the direction you asked for. A straight cross-fade
    // tells you something changed; it does not tell you which way you went,
    // so eight panels all felt like the same place. The outgoing one leaves
    // towards where you came from and the incoming one arrives from where
    // you are headed — the strip above reads left to right, so the panels
    // under it have to as well.
    property real tabSlide: 0
    property int tabDir: 1
    readonly property real tabTravel: 16

    Connections { target: GlobalStates; function onTabWanted(index) { if (root.expanded) root.tabIndex = index; } }
    onTabIndexChanged: {
        if (shownTab === tabIndex) return;
        tabDir = tabIndex > shownTab ? 1 : -1;
        tabSwap.restart();
    }

    SequentialAnimation {
        id: tabSwap

        ParallelAnimation {
            NumberAnimation {
                target: root; property: "tabOpacity"; to: 0
                duration: 90
                easing.type: Easing.BezierSpline
                easing.bezierCurve: root.leaveCurve
            }

            NumberAnimation {
                target: root; property: "tabSlide"
                to: -root.tabTravel * root.tabDir
                duration: 90
                easing.type: Easing.BezierSpline
                easing.bezierCurve: root.leaveCurve
            }
        }

        ScriptAction {
            script: {
                root.shownTab = root.tabIndex;
                root.tabSlide = root.tabTravel * root.tabDir;
            }
        }

        ParallelAnimation {
            NumberAnimation {
                target: root; property: "tabSlide"; to: 0
                duration: 300
                easing.type: Easing.BezierSpline
                easing.bezierCurve: root.glide
            }

            NumberAnimation {
                target: root; property: "tabOpacity"; to: 1
                duration: 200
                easing.type: Easing.BezierSpline
                easing.bezierCurve: root.glide
            }
        }

        onFinished: if (root.shownTab !== root.tabIndex) tabSwap.restart()
    }

    readonly property bool opening: expanded || peeking || messageOpen

    // motion: one long glide in, a quick ease out, both axes together.
    // Notifications (messageOpen) keep their original motion untouched:
    // msgPhase stays on while a message is open and until it has folded away.
    readonly property list<real> glide: [0.16, 1, 0.3, 1, 1, 1]
    readonly property list<real> leaveCurve: [0.4, 0, 0.9, 0.4, 1, 1]
    property bool msgPhase: false
    Timer { id: msgOff; interval: 900; onTriggered: root.msgPhase = root.messageOpen }

    // ---- keyboard ------------------------------------------------------
    //
    // Eight panels and no way through them but the mouse. Every sequence
    // here is Ctrl-prefixed on purpose: the Assistant and Reminders panels
    // own text fields, and a bare digit or arrow would land in whatever
    // you were in the middle of typing.
    function step(by) {
        if (!expanded) return;
        const n = tabs.length;
        tabIndex = (tabIndex + by + n) % n;
    }

    // Instantiator, not Repeater: a Shortcut is not an Item, and Repeater
    // refuses a non-Item delegate with a log warning and nothing on screen —
    // the shortcuts simply never existed.
    Instantiator {
        model: root.tabs.length

        delegate: Shortcut {
            required property int index

            sequence: "Ctrl+" + (index + 1)
            enabled: root.expanded
            onActivated: root.tabIndex = index
        }
    }

    Shortcut {
        sequences: ["Ctrl+Tab", "Ctrl+Right"]
        enabled: root.expanded
        onActivated: root.step(1)
    }

    Shortcut {
        sequences: ["Ctrl+Shift+Tab", "Ctrl+Left"]
        enabled: root.expanded
        onActivated: root.step(-1)
    }

    // Hover feedback now lives on the island's own surface, since the pill
    // it used to tint is gone.
    //
    // Opening firms the surface all the way up, tracking the box's own
    // growth. A 150px pill at 85% over a wallpaper reads as glass; the same
    // 85% on a 460px panel full of text, over a terminal full of text, is
    // just two documents stacked on each other — and that is exactly the
    // moment the old binding dropped ink back to zero.
    ink: opening ? openProgress : islandHover.hovered ? 0.4 : 0

    Behavior on ink {
        NumberAnimation { duration: Theme.anim.fast }
    }

    // How far the panel has actually grown, 0..1 — the single clock
    // everything else animates against. Tying content to real geometry
    // instead of its own timer keeps the two from ever drifting apart.
    // Which body the notch is showing. Hub, a panel and a message are three
    // different layouts, so they hand over the way the tabs do rather than
    // cross-fading: whichever is leaving goes first, the box resizes while
    // nothing is painted, and the arriving one lands in a settled box.
    readonly property string bodyMode: expanded ? "panel"
        : messageOpen ? "message"
        : "hub"
    property string shownBody: "hub"
    property real bodyOpacity: 1

    onBodyModeChanged: if (shownBody !== bodyMode) bodySwap.restart()

    SequentialAnimation {
        id: bodySwap

        NumberAnimation {
            target: root; property: "bodyOpacity"; to: 0
            duration: Math.round(Theme.anim.fast * 0.7)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.anim.emphasizedAccel
        }

        ScriptAction { script: root.shownBody = root.bodyMode }

        PauseAnimation { duration: root.msgPhase ? Math.round(Theme.anim.medium * 0.5) : 0 }

        NumberAnimation {
            target: root; property: "bodyOpacity"; to: 1
            duration: Math.round(Theme.anim.medium * 0.6)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.anim.emphasizedDecel
        }

        onFinished: if (root.shownBody !== root.bodyMode) bodySwap.restart()
    }

    readonly property real dropTarget: !opening ? 0
        : shownBody === "panel" ? tabHeight
        : shownBody === "message" ? messageBody.implicitHeight + Theme.spacing.md + Theme.spacing.lg - Theme.bar.height
        : infoContent.implicitHeight + Theme.spacing.lg
    readonly property real dropNow: Math.max(0, height - Theme.bar.height)
    readonly property real openProgress: dropTarget > 4
        ? Math.max(0, Math.min(1, dropNow / dropTarget)) : 0

    // Content holds back until the box is most of the way open, then eases
    // in — so nothing is ever drawn into a box still visibly resizing.
    // Closing uses a higher gate than opening: text should be gone before the
    // surface starts collapsing, otherwise it looks squeezed on the way out.
    readonly property real revealGate: opening ? 0.42 : 0.62
    readonly property real reveal: {
        const t = Math.max(0, Math.min(1, (openProgress - revealGate) / (1 - revealGate)));
        return t * t * (3 - 2 * t);
    }

    implicitWidth: expanded ? Theme.notch.expandedWidth
        : messageOpen ? Theme.notch.expandedWidth
        : peeking ? Theme.notch.infoWidth
        : Math.max(Theme.notch.minWidth, compact.implicitWidth + Theme.spacing.lg * 2)
    implicitHeight: Theme.bar.height + dropTarget

    // Collapsed it's a block with small square-ish corners (dot-pixel style; it was a
    // round pill); as it opens, the corners move to the card radius the rest of the bar uses.
    readonly property real pillRadius: Math.min(Theme.bar.height / 2, 10)
    topRadius: pillRadius + (Theme.bar.radius - pillRadius) * openProgress
    bottomRadius: pillRadius
        + (Theme.bar.radius + Theme.notch.expandedRadius - pillRadius) * openProgress

    // Emphasised in, quicker out — the asymmetry is what reads as "settling"
    // rather than "springing". No overshoot on the box itself: with clipped
    // content a bounce past the target looks like a glitch.
    //
    // The two axes are deliberately not in lockstep. Opening, width finishes
    // first so the pill stretches and *then* drops — it unfolds instead of
    // scaling. Closing runs it backwards: the height lifts away first, and
    // the width narrows last, back into the pill.
    Behavior on implicitWidth {
        NumberAnimation {
            duration: root.msgPhase
                ? (root.opening ? Math.round(Theme.anim.slow * 0.78) : Theme.anim.medium)
                : (root.opening ? 440 : 260)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.msgPhase
                ? (root.opening ? Theme.anim.emphasizedDecel : Theme.anim.emphasizedAccel)
                : (root.opening ? root.glide : root.leaveCurve)
        }
    }
    Behavior on implicitHeight {
        NumberAnimation {
            duration: root.msgPhase
                ? (root.opening ? Theme.anim.slow : Math.round(Theme.anim.medium * 0.72))
                : (root.opening ? 440 : 260)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.msgPhase
                ? (root.opening ? Theme.anim.emphasizedDecel : Theme.anim.emphasizedAccel)
                : (root.opening ? root.glide : root.leaveCurve)
        }
    }

    HoverHandler { id: islandHover }

    // Dragging a file never raises a hover, and you cannot click while a
    // button is already held — so the notch has to open itself the moment a
    // drag arrives, or the shelf is unreachable by the only gesture meant to
    // reach it. Lives at the root so it works collapsed as well as open.
    DropArea {
        id: fileDrag
        anchors.fill: parent
        onEntered: drag => { if (!drag.hasUrls) drag.accepted = false; }
        // Where the pointer let go, so the catch happens under your hand
        // rather than in the middle of the pill regardless of where you
        // aimed.
        onPositionChanged: drag => root.dropX = drag.x

        onDropped: drop => {
            if (!drop.hasUrls) return;
            root.dropX = drop.x;
            Shelf.add(drop.urls);
            root.justAdded = drop.urls.length;
            addedTimer.restart();
            if (!Settings.theme.reduceMotion) {
                catchPlay.restart();
                kickPlay.restart();
            }
        }
    }

    // ---- catching a file ------------------------------------------------
    //
    // The drop was the one moment in the notch with no motion at all: the
    // label changed from "Drop to hold" to "2 files held" and that was the
    // whole event. You could not tell a successful catch from a reflow.
    property real dropX: 0
    // 1 means finished. Starts finished so nothing is drawn at launch.
    property real catchPhase: 1
    property real catchKick: 0

    NumberAnimation {
        id: catchPlay
        target: root
        property: "catchPhase"
        from: 0
        to: 1
        duration: 620
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Theme.anim.emphasizedDecel
    }

    // The pill itself takes the hit. Swell, then settle — the same shape a
    // swallow makes.
    SequentialAnimation {
        id: kickPlay

        NumberAnimation {
            target: root; property: "catchKick"; to: 1
            duration: 130
            easing.type: Easing.OutQuad
        }
        NumberAnimation {
            target: root; property: "catchKick"; to: 0
            duration: 380
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.glide
        }
    }

    // ---- how the island carries itself ---------------------------------
    //
    // Everything used to move on one curve at one speed, so nothing in the
    // notch had any weight: the box arrived at its new size and stopped
    // dead, every time, whether it had travelled four pixels or four
    // hundred. These two numbers are the real velocity of the surface,
    // smoothed — and everything that should feel heavy hangs off them.
    //
    // They are read from geometry rather than driven by the animations, so
    // any motion gets it: opening, folding, a face that changes width, the
    // panel swapping to a taller one. One mechanism, not one per effect.
    property real prevW: 0
    property real prevH: 0
    property real flexX: 0
    property real flexY: 0

    // Merged with the creature's eye tracking below: QML takes one handler
    // per signal, and two declarations silently cost you the first one.
    function measure() {
        const dw = width - prevW;
        const dh = height - prevH;
        prevW = width;
        prevH = height;
        // the rubbery squash/stretch read as wobble everywhere but the notification drop
        if (Settings.theme.reduceMotion || !root.msgPhase) return;

        // Width and height both change in the same frame while the island
        // animates, so this runs twice per frame. The second pass sees no
        // movement at all — and the first version let it overwrite what the
        // first pass had just measured, which pinned both numbers at zero
        // and made the whole effect invisible while looking correct.
        if (dw === 0 && dh === 0) return;

        relax.stop();
        // Divisors picked from the real per-frame deltas, not guessed: a
        // fast open moves the box about five pixels a frame, so dividing by
        // twenty-odd capped the whole effect at a tenth of its range and it
        // measured as a 0.7% deformation — correct in every part, invisible
        // as a whole.
        if (dw !== 0) flexX = Math.max(-1, Math.min(1, dw / 5));
        if (dh !== 0) flexY = Math.max(-1, Math.min(1, dh / 6));
        settle.restart();
    }

    // Movement stops without a final event saying so, so the relax has to
    // be its own timer: otherwise the surface keeps the last velocity it
    // ever saw and stays leaning.
    Timer {
        id: settle
        interval: 70
        onTriggered: relax.restart()
    }

    // Each assignment re-aims the easing at the newest velocity, so this
    // reads as a smoothed speed while the box moves and falls to nothing
    // on its own once it stops.
    // No Behavior on these two, deliberately. A Behavior is re-aimed on
    // every assignment, and these are assigned every frame the box moves —
    // the easing never finished a run, so the value crawled and the whole
    // effect measured as zero while every individual piece looked correct.
    //
    // The velocity it reads already comes from an eased animation, so it is
    // smooth on its own. It needs no smoothing, only a way back to rest.
    SequentialAnimation {
        id: relax

        NumberAnimation {
            targets: [root]
            properties: "flexX,flexY"
            to: 0
            duration: 240
            easing.type: Easing.OutQuad
        }
    }

    // Squash and stretch, the oldest trick there is: a shape travelling
    // fast is longer along the way it travels and thinner across it. The
    // geometry never moves — only the paint — so the clipped content keeps
    // the exact box the old code was careful to give it.
    //
    // Pinned at the top edge, because the island hangs off the bar and
    // scaling about its middle would lift it clear of it.
    transform: Scale {
        origin.x: root.width / 2
        origin.y: 0
        xScale: 1 + root.catchKick * 0.035 + root.flexX * 0.085 - root.flexY * 0.055
        yScale: 1 - root.catchKick * 0.045 + root.flexY * 0.09 - root.flexX * 0.045
    }

    // A drag widens the pill into a target rather than opening the panel:
    // the same move the volume nudge makes. The files land on the shelf,
    // and the Shelf tab is there when you actually want to look at them.
    readonly property bool dragging: fileDrag.containsDrag
    property int justAdded: 0

    Timer {
        id: addedTimer
        interval: 1800
        onTriggered: root.justAdded = 0
    }

    Leave {
        active: root.expanded && !GlobalStates.capturing
        hovered: islandHover.hovered || root.bgHovered
        onDismissed: GlobalStates.assistantOpen = false
    }

    // Keep the nudge on screen while the pointer is on it, same as the old
    // OSD pill did.
    Binding {
        target: Events
        property: "held"
        value: true
        when: root.levelKind !== "" && islandHover.hovered
    }

    // ---- weekly-quota drop ---------------------------------------------

    // Fires only on a genuine rise, and only once a first reading has been
    // seen — otherwise the 0 → 51% that lands when the statusline first
    // reports would set it off on every shell start.
    property int lastWeekly: -1

    Connections {
        target: ClaudeWatch
        function onSevenDayChanged() {
            const next = ClaudeWatch.sevenDay;
            if (!ClaudeWatch.usageKnown) return;
            if (root.lastWeekly < 0) {
                root.lastWeekly = next;
                return;
            }
            const rose = next > root.lastWeekly;
            root.lastWeekly = next;
            if (!rose || !Settings.notch.quotaDrop) return;
            if (!root.onFocusedScreen) return;
            if (root.opening || Settings.theme.reduceMotion || droplet.busy) return;
            droplet.play(next + "%", "");
        }
    }

    UsageDroplet {
        id: droplet
        // Quota is a caution signal, so it borrows the theme's error colour
        // and stays in step with the wallpaper palette.
        accent: Colors.errorColor
        y: 0
        width: root.width + headroom
        pillWidth: root.width
        pillHeight: Theme.bar.height
        surface: root.fill
        allowed: !root.opening
        z: -1
    }

    // ---- notification drop (leaves to the left) -------------------------

    readonly property var dropApps: Settings.notch.notifyApps
        .split(",").map(a => a.trim().toLowerCase()).filter(a => a !== "")

    Connections {
        target: Notifications
        function onArrived(key, data) {
            if (!Settings.notch.notifyDrop) return;
            const name = (data.appName ?? "").toLowerCase();
            const entry = (data.desktopEntry ?? "").toLowerCase();
            const match = root.dropApps.some(a => name.includes(a) || entry.includes(a));
            if (!match) return;

            if (!root.onFocusedScreen) return;
            if (Settings.theme.reduceMotion) return;
            root.enqueue(key, data);
        }
    }

    property string pendingKey: ""
    property var pendingData: null

    // ---- the queue -------------------------------------------------------
    //
    // Messages used to be thrown away rather than held. Three separate
    // conditions dropped one on the floor — a panel already up, the notch
    // open, or the bead still in flight — and the only one that was handled
    // replaced the message on screen, which lost the first one instead of
    // the second. A burst from a group chat therefore showed you whichever
    // message happened to win the race.
    property var messageQueue: []

    // A burst should not own the notch for a minute. Past this the oldest
    // one waiting is let go; it is still in the missed list either way.
    readonly property int queueCap: 3

    function enqueue(key, data) {
        // The same notification arriving again is an edit, not a new
        // message: WhatsApp rewrites one as a chat gains messages.
        if (root.messageOpen && key === root.messageKey) {
            GlobalStates.notchMessageData = data;
            return;
        }
        if (root.pendingKey === key) {
            root.pendingData = data;
            return;
        }

        const next = root.messageQueue.filter(m => m.key !== key);
        next.push({ key: key, data: data });
        while (next.length > root.queueCap) next.shift();
        root.messageQueue = next;
        root.pump();
    }

    function pump() {
        if (root.messageQueue.length === 0) return;
        // Every one of these clears on its own and pumps again.
        if (root.messageOpen || root.opening || notifDroplet.busy) return;
        if (root.pendingKey !== "") return;

        const next = root.messageQueue[0];
        root.messageQueue = root.messageQueue.slice(1);
        root.pendingKey = next.key;
        root.pendingData = next.data;
        notifDroplet.play("", Notifications.iconFor(next.data));
    }

    // A beat between messages, or two in a row read as one panel flickering
    // rather than as two things that happened.
    Timer {
        id: pumpTimer
        interval: 420
        onTriggered: root.pump()
    }

    onMessageOpenChanged: {
        if (messageOpen) { msgOff.stop(); msgPhase = true; }
        else { msgOff.restart(); pumpTimer.restart(); }
    }
    onOpeningChanged: if (!opening) pumpTimer.restart()

    UsageDroplet {
        id: notifDroplet
        direction: -1
        // The panel opens only once the bead is fully reabsorbed, so the
        // whole thing reads as one gesture: out, home, then unfold.
        onLanded: {
            if (root.pendingKey === "") return;
            GlobalStates.notchMessageKey = root.pendingKey;
            GlobalStates.notchMessageData = root.pendingData;
            GlobalStates.notchMessageScreen = root.screenName;
            root.pendingKey = "";
            root.pendingData = null;
        }
        // Deliberately not a theme colour: this one reads as "WhatsApp",
        // matching the green of the icon the drop is carrying.
        accent: "#25D366"
        // Held out noticeably longer than the quota bead: this one is worth
        // turning your head for, the other is just a tick.
        holdDuration: Theme.notch.notifyHold
        y: 0
        x: -headroom
        width: root.width + headroom
        pillWidth: root.width
        pillHeight: Theme.bar.height
        surface: root.fill
        allowed: !root.opening
        z: -1
    }

    // ---- compact face -------------------------------------------------

    Item {
        id: compactArea
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: Theme.bar.height
        clip: true

        // The weather, seen from inside. Sun, stars, haze, cloud, mist,
        // drizzle, rain, snow and a storm that flashes — the pill is the
        // only piece of glass on this desktop, so it may as well get wet.
        //
        // z matters here: the island paints its own surface at -1, so the
        // first version sat at -2 and was drawn behind it — perfectly
        // invisible. This belongs between the surface and the text.
        WeatherSkin {
            anchors.fill: parent
            z: 0
            visible: Settings.notch.weatherSkin && Weather.current !== null
                && opacity > 0.01
            // The weather belongs to the pill. Open, this band is the panel's
            // header, and rain running down behind a row of tab buttons just
            // reads as scratches on the glass.
            opacity: 1 - root.openProgress

            code: Weather.current?.code ?? -1
            day: Weather.current?.day ?? true
            temp: Weather.current?.temp ?? NaN
            wind: Weather.current?.wind ?? 0
            motion: !Settings.theme.reduceMotion

            // Masked to the island's own corners. Open, the band is the top
            // of a taller card and its bottom edge is not a corner at all.
            radiusTop: root.topRadius
            radiusBottom: root.bottomRadius * (1 - root.openProgress)

        }

        // ---- the drop target -------------------------------------------
        //
        // A drag has to be told it has somewhere to land. Nothing used to
        // mark the pill as a target at all: you aimed at a label and hoped.
        Rectangle {
            anchors.fill: parent
            z: 1
            color: "transparent"
            radius: root.topRadius
            border.width: 2
            border.color: Qt.alpha(Colors.primary, root.dragging ? armPulse : 0)
            visible: root.dragging

            property real armPulse: 0.45

            SequentialAnimation on armPulse {
                running: root.dragging && !Settings.theme.reduceMotion
                loops: Animation.Infinite
                NumberAnimation { to: 0.95; duration: 620; easing.type: Easing.InOutSine }
                NumberAnimation { to: 0.45; duration: 620; easing.type: Easing.InOutSine }
            }
        }

        // ---- the catch ---------------------------------------------------
        //
        // Everything below is driven off one eased number, so the pieces
        // cannot drift out of step with each other and a rebuild cannot
        // restart them halfway.
        Item {
            anchors.fill: parent
            z: 2
            visible: root.catchPhase < 1
            opacity: 1 - root.catchPhase * root.catchPhase * root.catchPhase

            // The shockwave, from where you let go.
            Rectangle {
                readonly property real reach: 14 + root.catchPhase * 86

                x: root.dropX - width / 2
                y: parent.height / 2 - height / 2
                width: reach
                height: reach
                radius: reach / 2
                color: "transparent"
                border.width: 2.5 * (1 - root.catchPhase)
                border.color: Colors.primary
            }

            // The files, falling in and being swallowed. Three at most —
            // past that it is confetti, not a count.
            Repeater {
                model: Math.min(root.justAdded, 3)

                Rectangle {
                    id: chip

                    required property int index

                    readonly property int shown: Math.min(root.justAdded, 3)
                    readonly property real lane: index - (shown - 1) / 2
                    // Each one leaves a beat after the one before it, and
                    // they all still land inside the same single run.
                    readonly property real t: Math.max(0, Math.min(1,
                        root.catchPhase * 1.45 - index * 0.13))

                    width: 15 * (1 - t * 0.8)
                    height: width * 1.3
                    radius: 3
                    x: root.dropX + lane * 17 * (1 - t) - width / 2
                    y: -20 + (parent.height / 2 + 20) * t - height / 2
                    opacity: 1 - t * t
                    color: Colors.primaryContainer

                    Text {
                        anchors.centerIn: parent
                        text: "draft"
                        font.family: Theme.font.icons
                        font.pixelSize: Math.max(1, parent.width * 0.72)
                        color: Colors.textOnPrimaryContainer
                    }
                }
            }
        }

        // The whole pill is the button, and it has to outlive the compact
        // face: hovering fades that face to nothing, and a target living
        // inside it would go invisible — and therefore dead — exactly when
        // you were about to click. Disabled once open so the header's own
        // controls and the tab strip get their clicks.
        MouseArea {
            anchors.fill: parent
            z: -1
            enabled: !root.expanded && !root.messageOpen
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: GlobalStates.toggleAssistant(root.screenName)
        }

        // Scrolling the pill changes the volume — the same gesture the left
        // island already uses for brightness, so the bar only teaches it
        // once. The OSD face it triggers is the notch's own, so the pill
        // shows you the number you are changing.
        WheelHandler {
            enabled: !root.expanded && !root.messageOpen
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => {
                const by = event.angleDelta.y > 0 ? 0.03 : -0.03;
                Audio.setVolume(Math.max(0, Math.min(1, Audio.volume + by)));
            }
        }

        RowLayout {
            id: compact
            anchors.centerIn: parent

            // Follow-through: the face is lighter than the box, so it
            // arrives a moment after it and overshoots slightly on the way
            // back. Nothing else in the notch had any lag at all, which is
            // why every move read as one rigid piece.
            transform: Translate { y: -root.flexY * 13 }

            // Slides out of the way as the panel buttons arrive, instead of
            // disappearing: it is still the thing the eye follows from the
            // collapsed pill into the opened panel.
            anchors.horizontalCenterOffset: root.opening
                ? Math.max(0, root.width / 2 - width / 2 - Theme.bar.padding
                    - (root.expanded ? 36 : 4))
                : 0

            Behavior on anchors.horizontalCenterOffset {
                NumberAnimation {
                    duration: 440
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: root.glide
                }
            }
            // Stays on screen while the box grows, then hands over: letting
            // it vanish at the first click gave the eye nothing to follow,
            // so the panel read as a separate page instead of the island
            // opening.
            //
            // But every open face brings its own heading, so keeping this
            // one past the transition only ever doubled it up — the panel
            // had the activity line clipped mid-word between the tab strip
            // and the creature, and the Hub printed the very same sentence
            // twice, forty pixels apart.
            opacity: root.opening ? 1 - root.reveal : 1
            visible: opacity > 0.01
            spacing: Theme.bar.gap

            Behavior on opacity {
                NumberAnimation { duration: Theme.anim.fast }
            }

            // No pill of its own: collapsed, the island *is* the pill (see
            // topRadius/bottomRadius below), so drawing another rounded box
            // inside it would just read as a shape within a shape.
            Item {
                Layout.alignment: Qt.AlignVCenter
                // Follows `faces` with no animation of its own: `faces` is
                // already eased, and stacking a second tween here made the
                // clip lag the text by both durations, chopping lyrics as
                // they changed.
                implicitWidth: faces.implicitWidth
                implicitHeight: Theme.button.size
                clip: true

                Item {
                    id: faces
                    anchors.centerIn: parent
                    // Capped, because the leak prints whatever his state
                    // happens to be and a long line would otherwise push
                    // the notch into the islands either side of it.
                    implicitWidth: shown
                        ? Math.min(shown.implicitWidth, Theme.notch.expandedWidth)
                        : 0
                    implicitHeight: Theme.button.size

                    // Deliberately not animated: the island's implicitWidth
                    // already eases, and animating here too made the two
                    // stack, so the clip trailed the text by both durations.
                    readonly property Item target: root.activity === "drop" ? dropFace
                        : root.activity === "level" ? levelFace
                        : root.activity === "flash" ? flashFace
                        : root.activity === "record" ? recordFace
                        : root.activity === "claude" ? claudeFace
                        : root.activity === "timer" ? timerFace
                        : root.activity === "media" ? mediaFace
                        : clockFace

                    // `shown` lags `target` on purpose: the swap below hands
                    // over only once the outgoing face has faded, so the pill
                    // resizes around nothing visible instead of squeezing live
                    // text. Width follows `shown`, so it retargets mid-sequence.
                    property Item shown: target
                    property real swapOpacity: 1
                    property real swapSlide: 0
                    // A face arrives slightly small and springs out to
                    // size. Seven pixels of travel and a plain fade was
                    // not a hand-off, it was a redraw you happened to
                    // catch mid-frame.
                    property real swapScale: 1

                    scale: swapScale

                    onTargetChanged: {
                        if (shown === target) return;
                        swap.restart();
                    }

                    SequentialAnimation {
                        id: swap

                        ParallelAnimation {
                            NumberAnimation {
                                target: faces; property: "swapOpacity"; to: 0
                                duration: Theme.anim.fast
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Theme.anim.emphasizedAccel
                            }
                            NumberAnimation {
                                target: faces; property: "swapSlide"; to: -16
                                duration: Theme.anim.fast
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Theme.anim.emphasizedAccel
                            }
                            NumberAnimation {
                                target: faces; property: "swapScale"; to: 0.9
                                duration: Theme.anim.fast
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Theme.anim.emphasizedAccel
                            }
                        }

                        ScriptAction {
                            script: {
                                faces.shown = faces.target;
                                faces.swapSlide = 16;
                                faces.swapScale = 0.9;
                            }
                        }

                        // Let the pill travel most of the way to its new width
                        // before the incoming face appears.
                        PauseAnimation { duration: Math.round(Theme.anim.medium * 0.55) }

                        ParallelAnimation {
                            NumberAnimation {
                                target: faces; property: "swapOpacity"; to: 1
                                duration: Theme.anim.medium
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Theme.anim.emphasizedDecel
                            }
                            NumberAnimation {
                                target: faces; property: "swapSlide"; to: 0
                                duration: Math.round(Theme.anim.medium * 1.25)
                                easing.type: Easing.OutBack
                                easing.overshoot: Theme.anim.overshoot
                            }
                            NumberAnimation {
                                target: faces; property: "swapScale"; to: 1
                                duration: Math.round(Theme.anim.medium * 1.25)
                                easing.type: Easing.OutBack
                                easing.overshoot: Theme.anim.overshoot * 1.5
                            }
                        }

                        onFinished: if (faces.shown !== faces.target) swap.restart()
                    }

                    // --- Claude session ---
                    RowLayout {
                        id: claudeFace
                        anchors.centerIn: parent
                        spacing: Theme.spacing.sm
                        anchors.verticalCenterOffset: faces.swapSlide
                        opacity: faces.shown === claudeFace ? faces.swapOpacity : 0
                        visible: opacity > 0.01

                        Rectangle {
                            id: dot
                            Layout.alignment: Qt.AlignVCenter
                            implicitWidth: 8
                            implicitHeight: 8
                            radius: 4
                            color: ClaudeWatch.state === "working" ? Colors.primary
                                : ClaudeWatch.state === "waiting" ? Colors.tertiary
                                : Colors.outline

                            Behavior on color {
                                ColorAnimation { duration: Theme.anim.medium }
                            }

                            // Only while it can be seen: it runs for as long as a session does
                            readonly property bool pulsing: claudeFace.visible && (ClaudeWatch.state === "working" || ClaudeWatch.state === "waiting")
                            property real beat: 0      // seconds
                            readonly property real wave: pulsing ? 0.5 - 0.5 * Math.cos(beat / (ClaudeWatch.state === "waiting" ? 1.8 : 1.3) * 2 * Math.PI) : 0
                            opacity: ClaudeWatch.state === "working" ? 1 - 0.75 * wave : 1
                            scale: ClaudeWatch.state === "waiting" ? 1 + 0.4 * wave : 1
                            FrameAnimation {
                                running: dot.pulsing
                                onTriggered: dot.beat += Math.min(0.1, frameTime)
                                onRunningChanged: dot.beat = 0
                            }
                        }

                        Marquee {
                            Layout.alignment: Qt.AlignVCenter
                            maxWidth: Theme.notch.maxLabel
                            // While it's working, show the actual job; between
                            // turns fall back to the short status label.
                            text: ClaudeWatch.state === "working"
                                ? ClaudeWatch.activityText
                                : ClaudeWatch.label
                            font.family: Theme.font.family
                            font.pixelSize: Theme.font.normal
                            font.weight: Font.DemiBold
                            color: Colors.textOnSurface
                        }
                    }

                    // --- live activity: charging, "Connected to …" ---
                    RowLayout {
                        id: flashFace
                        anchors.centerIn: parent
                        spacing: Theme.spacing.sm
                        anchors.verticalCenterOffset: faces.swapSlide
                        opacity: faces.shown === flashFace ? faces.swapOpacity : 0
                        visible: opacity > 0.01

                        Text {
                            Layout.alignment: Qt.AlignVCenter
                            text: Look.flashIcon
                            font.family: Theme.font.icons
                            font.pixelSize: 20
                            color: Look.flashIcon.startsWith("battery") ? "#34c759" : Colors.primary
                            SequentialAnimation on scale {
                                running: flashFace.visible
                                loops: Animation.Infinite
                                NumberAnimation { to: 1.18; duration: 520; easing.type: Easing.OutQuad }
                                NumberAnimation { to: 1; duration: 520; easing.type: Easing.InQuad }
                            }
                        }
                        Words {
                            Layout.alignment: Qt.AlignVCenter
                            text: Look.flash
                            font.weight: Font.DemiBold
                        }
                    }

                    // --- Focus timer ---
                    RowLayout {
                        id: timerFace
                        anchors.centerIn: parent
                        spacing: Theme.spacing.sm
                        anchors.verticalCenterOffset: faces.swapSlide
                        opacity: faces.shown === timerFace ? faces.swapOpacity : 0
                        visible: opacity > 0.01

                        Shape {
                            id: timerRing
                            Layout.alignment: Qt.AlignVCenter
                            implicitWidth: 18
                            implicitHeight: 18
                            preferredRendererType: Shape.CurveRenderer

                            readonly property real progress: {
                                const total = (Pomodoro.phase === "work" ? Pomodoro.workMinutes : Pomodoro.breakMinutes) * 60;
                                return total > 0 ? Math.max(0, Math.min(1, 1 - Pomodoro.remaining / total)) : 0;
                            }
                            readonly property color ring: Pomodoro.phase === "work" ? Colors.primary : Colors.tertiary

                            ShapePath {
                                strokeWidth: 2.5
                                strokeColor: Qt.alpha(Colors.textOnSurface, 0.2)
                                fillColor: "transparent"

                                PathAngleArc {
                                    centerX: 9; centerY: 9; radiusX: 7; radiusY: 7
                                    startAngle: -90; sweepAngle: 360
                                }
                            }

                            ShapePath {
                                strokeWidth: 2.5
                                strokeColor: timerRing.ring
                                fillColor: "transparent"
                                capStyle: ShapePath.RoundCap

                                PathAngleArc {
                                    centerX: 9; centerY: 9; radiusX: 7; radiusY: 7
                                    startAngle: -90
                                    sweepAngle: Math.max(0.5, 360 * timerRing.progress)
                                }
                            }
                        }

                        Words {
                            Layout.alignment: Qt.AlignVCenter
                            text: Pomodoro.remainingText
                            font.weight: Font.DemiBold
                            font.features: { "tnum": 1 }
                        }

                        Words {
                            quiet: true
                            Layout.alignment: Qt.AlignVCenter
                            text: Pomodoro.phase === "work" ? "focus" : "break"
                        }
                    }

                    // --- Now playing / synced lyrics ---
                    RowLayout {
                        id: mediaFace
                        anchors.centerIn: parent
                        spacing: Theme.spacing.sm
                        anchors.verticalCenterOffset: faces.swapSlide
                        opacity: faces.shown === mediaFace ? faces.swapOpacity : 0
                        visible: opacity > 0.01

                        Text {
                            Layout.alignment: Qt.AlignVCenter
                            text: Media.playing ? "music_note" : "pause"
                            font.family: Theme.font.icons
                            font.pixelSize: Theme.font.normal
                            color: Colors.primary
                        }

                        Marquee {
                            Layout.alignment: Qt.AlignVCenter
                            maxWidth: Theme.notch.maxLabel
                            // The synced line when the track has lyrics,
                            // otherwise just what's playing.
                            text: {
                                if (Settings.notch.showLyrics && Lyrics.synced && Lyrics.currentIndex >= 0
                                    && Lyrics.currentIndex < Lyrics.lines.length) {
                                    return Lyrics.lines[Lyrics.currentIndex].text || "♪";
                                }
                                return Media.title + (Media.artist !== "" ? " — " + Media.artist : "");
                            }
                            font.family: Theme.font.family
                            font.pixelSize: Theme.font.normal
                            font.weight: Font.DemiBold
                            color: Colors.textOnSurface
                        }
                    }

                    // --- Recording ---
                    //
                    // The one face that is not just a readout: stop and
                    // pause live in the pill. A capture you have to go
                    // find a window to end is a capture that runs thirty
                    // seconds too long, every time.
                    RowLayout {
                        id: recordFace
                        anchors.centerIn: parent
                        spacing: Theme.spacing.sm
                        anchors.verticalCenterOffset: faces.swapSlide
                        opacity: faces.shown === recordFace ? faces.swapOpacity : 0
                        visible: opacity > 0.01

                        Rectangle {
                            Layout.alignment: Qt.AlignVCenter
                            implicitWidth: 10
                            implicitHeight: 10
                            radius: 5
                            color: Colors.errorColor
                            // Breathing, not blinking: a hard blink in the
                            // corner of your eye is the thing you end up
                            // covering with a window.
                            opacity: Recorder.paused ? 0.4 : pulse

                            property real pulse: 1

                            SequentialAnimation on pulse {
                                running: Recorder.recording && !Recorder.paused
                                    && !Settings.theme.reduceMotion
                                loops: Animation.Infinite
                                NumberAnimation { to: 0.35; duration: 900; easing.type: Easing.InOutSine }
                                NumberAnimation { to: 1; duration: 900; easing.type: Easing.InOutSine }
                            }
                        }

                        Words {
                            Layout.alignment: Qt.AlignVCenter
                            text: Recorder.paused ? "Paused" : Recorder.elapsedText
                            font.weight: Font.DemiBold
                            // Or the pill twitches wider every time a digit
                            // changes shape.
                            font.features: { "tnum": 1 }
                        }

                        // Built here rather than with IconButton: the pill
                        // gives these 40px of height to live in, and the
                        // shared button is sized for a panel.
                        Repeater {
                            model: [
                                { icon: Recorder.paused ? "play_arrow" : "pause", stop: false },
                                { icon: "stop", stop: true }
                            ]

                            Rectangle {
                                id: pillBtn

                                required property var modelData

                                Layout.alignment: Qt.AlignVCenter
                                implicitWidth: 28
                                implicitHeight: 28
                                radius: 14
                                color: modelData.stop
                                    ? (btnMouse.containsMouse ? Colors.errorColor : Colors.errorContainer)
                                    : (btnMouse.containsMouse ? Colors.surfaceContainerHighest : Colors.surfaceContainerHigh)

                                Behavior on color {
                                    ColorAnimation { duration: Theme.anim.fast }
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: pillBtn.modelData.icon
                                    font.family: Theme.font.icons
                                    font.pixelSize: 16
                                    color: pillBtn.modelData.stop
                                        ? (btnMouse.containsMouse ? Colors.textOnError : Colors.textOnErrorContainer)
                                        : Colors.textOnSurface
                                }

                                MouseArea {
                                    id: btnMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (pillBtn.modelData.stop) Recorder.stop();
                                        else Recorder.togglePause();
                                    }
                                }
                            }
                        }
                    }

                    // --- Clock (nothing else going on) ---
                    RowLayout {
                        id: clockFace
                        anchors.centerIn: parent
                        spacing: Theme.spacing.sm
                        anchors.verticalCenterOffset: faces.swapSlide
                        opacity: faces.shown === clockFace ? faces.swapOpacity : 0
                        visible: opacity > 0.01

                        Words {
                            Layout.alignment: Qt.AlignVCenter
                            text: Time.time
                            font.weight: Font.DemiBold
                            font.features: { "tnum": 1 }
                        }

                        Words {
                            quiet: true
                            Layout.alignment: Qt.AlignVCenter
                            text: Time.date
                        }
                    }

                    // --- File drag ---
                    RowLayout {
                        id: dropFace
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: faces.swapSlide
                        spacing: Theme.spacing.sm
                        opacity: faces.shown === dropFace ? faces.swapOpacity : 0
                        visible: opacity > 0.01

                        Text {
                            Layout.alignment: Qt.AlignVCenter
                            text: root.justAdded > 0 ? "inventory_2" : "download"
                            font.family: Theme.font.icons
                            font.pixelSize: Theme.font.normal
                            color: Colors.primary

                            // A small lift on each state, so the pill reads as
                            // catching the files rather than just relabelling.
                            SequentialAnimation on y {
                                running: root.dragging
                                loops: Animation.Infinite
                                alwaysRunToEnd: true
                                NumberAnimation { from: 0; to: -3; duration: 520; easing.type: Easing.InOutSine }
                                NumberAnimation { from: -3; to: 0; duration: 520; easing.type: Easing.InOutSine }
                            }
                        }

                        Words {
                            Layout.alignment: Qt.AlignVCenter
                            text: root.justAdded > 0
                                ? root.justAdded + (root.justAdded > 1 ? " files held" : " file held")
                                : "Drop to hold"
                            font.weight: Font.DemiBold
                        }

                        Words {
                            quiet: true
                            Layout.alignment: Qt.AlignVCenter
                            visible: Shelf.files.length > 0 && root.justAdded === 0
                            text: "· " + Shelf.files.length + " on shelf"
                        }
                    }


                    // --- Volume / brightness nudge ---
                    LevelFace {
                        id: levelFace
                        anchors.centerIn: parent
                        kind: root.levelKind === "" ? "volume" : root.levelKind
                        anchors.verticalCenterOffset: faces.swapSlide
                        opacity: faces.shown === levelFace ? faces.swapOpacity : 0
                        visible: opacity > 0.01
                    }
                }

            }
        }
    }

    // ---- hover (info) face ---------------------------------------------

    Item {
        anchors.top: compactArea.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: Theme.spacing.lg
        anchors.rightMargin: Theme.spacing.lg
        anchors.bottomMargin: Theme.spacing.lg
        clip: true
        // `reveal` is shared by every open state, so this has to name the
        // ones that aren't it — otherwise the info face paints underneath
        // the message panel.
        opacity: root.bodyOpacity * root.reveal
        visible: root.shownBody === "hub" && opacity > 0.01

        // Only smooths the hand-off when peek and expanded swap; the open and
        // close choreography lives inside NotchInfo, staged per section.
        Behavior on opacity {
            NumberAnimation { duration: Theme.anim.fast }
        }

        NotchInfo {
            id: infoContent
            reveal: root.reveal
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
        }
    }

    // ---- message face ---------------------------------------------------

    Item {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.topMargin: Theme.spacing.md
        anchors.leftMargin: Theme.spacing.lg
        anchors.rightMargin: Theme.spacing.lg
        anchors.bottomMargin: Theme.spacing.lg
        clip: true
        opacity: root.bodyOpacity * root.reveal
        visible: root.shownBody === "message" && opacity > 0.01
        transform: Translate { y: (1 - root.reveal) * 10 }

        Behavior on opacity {
            NumberAnimation { duration: Theme.anim.fast }
        }

        NotchMessage {
            id: messageBody
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top

            message: root.messageData
            notificationKey: root.messageKey
            canReply: root.messageOpen && Notifications.hasReply(root.messageKey)
            replyPlaceholder: root.messageOpen ? Notifications.replyPlaceholder(root.messageKey) : ""

            onReplyingChanged: {
                root.replying = replying;
                GlobalStates.notchFocus = replying;
            }

            onClosed: {
                Notifications.dismiss(root.messageKey);
                root.closeMessage();
            }
            onOpened: {
                Notifications.activate(root.messageKey);
                root.closeMessage();
            }
            onSent: text => {
                Notifications.reply(root.messageKey, text);
                root.closeMessage();
            }
        }
    }

    // ---- expanded face ------------------------------------------------

    Item {
        anchors.top: compactArea.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: Theme.spacing.lg
        anchors.rightMargin: Theme.spacing.lg
        anchors.bottomMargin: Theme.spacing.lg
        clip: true
        opacity: root.bodyOpacity * root.reveal
        visible: root.shownBody === "panel" && opacity > 0.01
        transform: Translate { y: (1 - root.reveal) * 10 }

        Behavior on opacity {
            NumberAnimation { duration: Theme.anim.fast }
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: Theme.spacing.md

            // All of them stay loaded: each keeps its scroll position,
            // typed draft and refresh timer, so switching tabs doesn't
            // throw away what you were in the middle of.
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                // Only one is ever visible, so moving the whole stack moves
                // whichever panel is on screen.
                transform: Translate { x: root.tabSlide }

                AssistantChat {
                    id: chat
                    anchors.fill: parent
                    visible: root.shownTab === 0
                    opacity: root.tabOpacity
                    open: root.expanded && root.shownTab === 0
                }

                MediaTab {
                    anchors.fill: parent
                    visible: root.shownTab === 1
                    opacity: root.tabOpacity
                    active: root.expanded && visible
                }

                FocusTab {
                    anchors.fill: parent
                    visible: root.shownTab === 2
                    opacity: root.tabOpacity
                    active: root.expanded && visible
                }

                RemindersTab {
                    anchors.fill: parent
                    visible: root.shownTab === 3
                    opacity: root.tabOpacity
                    active: root.expanded && visible
                }

                ScreenTimeTab {
                    anchors.fill: parent
                    visible: root.shownTab === 4
                    opacity: root.tabOpacity
                    active: root.expanded && visible
                }

                ShelfTab {
                    anchors.fill: parent
                    visible: root.shownTab === 5
                    opacity: root.tabOpacity
                    active: root.expanded && visible
                }

                ServicesTab {
                    anchors.fill: parent
                    visible: root.shownTab === 6
                    opacity: root.tabOpacity
                    active: root.expanded && visible
                }

                TodayTab {
                    anchors.fill: parent
                    visible: root.shownTab === 8
                    opacity: root.tabOpacity
                    active: root.expanded && visible
                }

                ControlsTab {
                    anchors.fill: parent
                    visible: root.shownTab === 9
                    opacity: root.tabOpacity
                    active: root.expanded && visible
                }

                DevTab {
                    id: devTab
                    anchors.fill: parent
                    visible: root.shownTab === 7
                    opacity: root.tabOpacity
                    active: root.expanded && visible
                }
            }
        }
    }

    // Present from the moment you hover, not only once the notch is pinned:
    // the hover panel is already a summary, so showing the way into each
    // panel beside it removes a whole step. Same strip position in both
    // states, so the icons never jump.
    NotchTabs {
        anchors.verticalCenter: compactArea.verticalCenter
        anchors.left: parent.left
        anchors.leftMargin: Theme.bar.padding
        tabs: root.tabs
        reveal: root.reveal
        // Not while a message is showing: it would sit on top of the sender's name.
        opacity: (root.expanded || root.peeking) ? 1 : 0
        visible: opacity > 0.01
        // While only peeking, nothing is selected yet — the Hub is showing.
        currentIndex: root.expanded ? root.tabIndex : -1

        onSelected: index => {
            if (!root.expanded) {
                // Straight from the Hub into that panel, pinned.
                root.tabIndex = index;
                root.shownTab = index;
                GlobalStates.toggleAssistant(root.screenName);
            } else if (index === root.tabIndex) {
                // Clicking the panel you are on folds the notch back up.
                GlobalStates.assistantOpen = false;
            } else {
                root.tabIndex = index;
            }
        }

        Behavior on opacity {
            NumberAnimation { duration: Theme.anim.fast }
        }
    }

    IconButton {
        anchors.verticalCenter: compactArea.verticalCenter
        anchors.right: parent.right
        anchors.rightMargin: Theme.bar.padding
        implicitWidth: 28
        implicitHeight: 28
        icon: "close"
        opacity: root.expanded ? root.reveal : 0
        visible: opacity > 0.01
        onClicked: GlobalStates.assistantOpen = false

        Behavior on opacity {
            NumberAnimation { duration: Theme.anim.fast }
        }
    }

    onWidthChanged: measure()
    onHeightChanged: measure()

    onExpandedChanged: {
        if (!expanded) return;
        chat.focusInput();
    }
}
