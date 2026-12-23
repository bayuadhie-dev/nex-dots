import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.components
import qs.services
import qs.theme

// Where the day actually went. The service has been counting seconds per
// window class all along; nothing ever showed the total back to you.
ColumnLayout {
    id: root

    property bool active: false

    readonly property var apps: ScreenTime.topToday(5)
    readonly property real todayTotal: {
        const day = ScreenTime.daily[ScreenTime.today()] ?? {};
        let sum = 0;
        for (const k in day) sum += day[k];
        return sum;
    }

    readonly property real yesterdayTotal: {
        const d = new Date();
        d.setDate(d.getDate() - 1);
        const day = ScreenTime.daily[d.toISOString().slice(0, 10)] ?? {};
        let sum = 0;
        for (const k in day) sum += day[k];
        return sum;
    }

    // The largest bar sets the scale, not the day's total: against a total
    // the top app is a sliver and everything under it is invisible.
    readonly property real peak: apps.length > 0 ? apps[0].seconds : 1

    // The last seven days, oldest first. The service has been keeping
    // fourteen all along and nothing ever read them back.
    readonly property var week: {
        const out = [];
        for (let back = 6; back >= 0; back--) {
            const d = new Date();
            d.setDate(d.getDate() - back);
            const day = ScreenTime.daily[d.toISOString().slice(0, 10)] ?? {};
            let sum = 0;
            for (const k in day) sum += day[k];
            out.push({ seconds: sum, label: "SMTWTFS".charAt(d.getDay()), today: back === 0 });
        }
        return out;
    }

    readonly property real weekPeak: {
        let m = 1;
        for (const d of week) m = Math.max(m, d.seconds);
        return m;
    }

    function span(seconds) {
        const h = Math.floor(seconds / 3600);
        const m = Math.floor((seconds % 3600) / 60);
        // "under a minute" as the hero number reads as an apology. The
        // headline wants a number, and the rows want to match it.
        return h > 0 ? h + "h " + m + "m" : m + "m";
    }

    function pretty(cls) {
        DesktopEntries.applications.values;
        const entry = cls !== "" ? DesktopEntries.heuristicLookup(cls) : null;
        return entry?.name ?? cls;
    }

    function iconOf(cls) {
        DesktopEntries.applications.values;
        const entry = cls !== "" ? DesktopEntries.heuristicLookup(cls) : null;
        return Quickshell.iconPath(entry?.icon ?? cls, true);
    }

    // One clock for every bar, living on the panel rather than inside the
    // delegates. The service reassigns its data every second, which rebuilds
    // both Repeaters — a growth animation owned by a delegate therefore
    // restarted from zero once a second, and the bars sat near empty
    // forever. Shared here, a rebuild inherits the finished value.
    property real bloom: 0

    onActiveChanged: {
        if (!active) {
            bloom = 0;
        } else if (Settings.theme.reduceMotion) {
            bloom = 1;
        } else {
            bloomIn.restart();
        }
    }

    NumberAnimation {
        id: bloomIn
        target: root
        property: "bloom"
        from: 0
        to: 1
        duration: Math.round(Theme.anim.slow * 1.6)
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Theme.anim.emphasizedDecel
    }

    // Staggered off that one clock: each bar starts a little later into
    // the run and still lands with the rest.
    function stage(i) {
        const start = Math.min(0.55, i * 0.07);
        const t = Math.max(0, Math.min(1, (bloom - start) / (1 - start)));
        return t * t * (3 - 2 * t);
    }

    spacing: Theme.spacing.md

    RowLayout {
        Layout.fillWidth: true
        Layout.fillHeight: false
        spacing: Theme.spacing.md

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            Words {
                text: root.span(root.todayTotal)
                font.pixelSize: Theme.font.clock
                font.weight: Font.DemiBold
            }

            Words {
                quiet: true
                text: "on screen today"
            }
        }

        // Only once there is a yesterday to compare against — on the first
        // day the arrow would always point down from nothing.
        RowLayout {
            id: trend
            visible: root.yesterdayTotal > 60
            spacing: 2

            readonly property real delta: root.todayTotal - root.yesterdayTotal

            Text {
                text: trend.delta >= 0 ? "trending_up" : "trending_down"
                font.family: Theme.font.icons
                font.pixelSize: Theme.font.large
                color: Colors.textOnSurfaceVariant
            }

            Words {
                quiet: true
                text: root.span(Math.abs(trend.delta))
            }
        }
    }

    // ---- the week ----
    RowLayout {
        Layout.fillWidth: true
        // Explicit, because a Layout nested in a Layout defaults to
        // fillHeight *true* — the week took the whole panel and squeezed
        // the app list underneath it to nothing.
        Layout.fillHeight: false
        Layout.preferredHeight: 52
        Layout.maximumHeight: 52
        spacing: Theme.spacing.xs

        Repeater {
            model: root.week

            ColumnLayout {
                id: col

                required property var modelData
                required property int index

                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 3

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                        anchors.right: parent.right
                        radius: 3
                        color: col.modelData.today ? Colors.primary
                            : Qt.alpha(Colors.secondary, 0.55)
                        // Grown from the floor, staggered left to right, so
                        // the week draws itself rather than being already
                        // there when you arrive.
                        height: parent.height * root.stage(col.index)
                            * Math.max(0.04, col.modelData.seconds / root.weekPeak)
                    }
                }

                Words {
                    Layout.alignment: Qt.AlignHCenter
                    text: col.modelData.label
                    font.pixelSize: 10
                    font.weight: col.modelData.today ? Font.DemiBold : Font.Normal
                    color: col.modelData.today ? Colors.primary : Colors.outline
                }
            }
        }
    }

    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true

        Words {
            anchors.centerIn: parent
            visible: root.apps.length === 0
            text: "Nothing counted yet today"
            font.pixelSize: Theme.font.small
            color: Qt.alpha(Colors.textOnSurfaceVariant, 0.7)
        }

        ColumnLayout {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: Theme.spacing.sm

            Repeater {
                model: root.apps

                RowLayout {
                    id: appRow

                    required property var modelData
                    required property int index
                    readonly property bool live: ScreenTime.currentClass === modelData.cls

                    Layout.fillWidth: true
                    spacing: Theme.spacing.sm

                    IconImage {
                        implicitSize: 20
                        source: root.iconOf(appRow.modelData.cls)
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 3

                        RowLayout {
                            Layout.fillWidth: true

                            Words {
                                Layout.fillWidth: true
                                text: root.pretty(appRow.modelData.cls)
                                elide: Text.ElideRight
                                font.pixelSize: Theme.font.small
                                font.weight: appRow.live ? Font.DemiBold : Font.Normal
                            }

                            Words {
                                quiet: true
                                text: root.span(appRow.modelData.seconds)
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 6
                            radius: 3
                            color: Colors.surfaceContainerHigh

                            Rectangle {
                                // The week leads, the apps follow it in.
                                width: parent.width * root.stage(appRow.index + 7)
                                    * Math.max(0.02, appRow.modelData.seconds / root.peak)
                                height: parent.height
                                radius: parent.radius
                                // The window you are in right now is the one
                                // still growing, so it gets the live colour.
                                color: appRow.live ? Colors.primary : Colors.secondary

                                Behavior on width {
                                    NumberAnimation { duration: Theme.anim.medium }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
