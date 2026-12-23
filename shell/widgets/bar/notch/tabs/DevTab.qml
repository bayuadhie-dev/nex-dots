import QtQuick
import QtQuick.Layouts
import qs.components
import qs.services
import qs.theme

// The project in front of you: its repo state, last CI run, what's
// listening, and what the machine is doing while it builds.
//
// The machine half is deliberately as complete as the system card on the
// left island — the whole point of moving telemetry into the notch was
// not having to open a second surface to see it. It is laid out wide and
// short rather than tall, because that is the shape of the panel.
ColumnLayout {
    id: root

    property bool active: false

    // Numbers only move while something is holding the poller open. The
    // left island holds one too; the counter is there so neither has to
    // know about the other.
    onActiveChanged: {
        SystemStats.users += active ? 1 : -1;
        if (active) DevWatch.refresh();
    }

    Component.onDestruction: if (active) SystemStats.users--

    spacing: Theme.spacing.md

    function speed(bytes) {
        return bytes >= 1e6 ? (bytes / 1e6).toFixed(1) + " MB/s"
            : Math.round(bytes / 1e3) + " kB/s";
    }

    function gib(bytes) {
        return (bytes / 1073741824).toFixed(1);
    }

    // A labelled bar. Three of these side by side carry what the system
    // card spends a column each on.
    component Gauge: ColumnLayout {
        id: gauge

        property string label: ""
        property real value: 0
        property string note: ""
        readonly property bool high: value >= Theme.system.high

        Layout.fillWidth: true
        Layout.preferredWidth: 1
        spacing: 2

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.spacing.xs

            Words {
                text: gauge.label
                font.pixelSize: Theme.system.labelSize
                font.weight: Font.DemiBold
                color: Colors.textOnSurfaceVariant
            }

            Item { Layout.fillWidth: true }

            Words {
                text: Math.round(gauge.value * 100) + "%"
                font.pixelSize: Theme.font.small
                font.weight: Font.Bold
                font.features: { "tnum": 1 }
                color: gauge.high ? Colors.errorColor : Colors.textOnSurface
            }
        }

        Item {
            Layout.fillWidth: true
            implicitHeight: Theme.system.barHeight

            Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: Colors.secondaryContainer
            }

            Rectangle {
                width: Math.max(height, parent.width * Math.min(1, gauge.value))
                height: parent.height
                radius: height / 2
                color: gauge.high ? Colors.errorColor : Colors.primary

                Behavior on width {
                    NumberAnimation { duration: Theme.anim.medium; easing.type: Easing.OutCubic }
                }
            }
        }

        Words {
            Layout.fillWidth: true
            visible: gauge.note !== ""
            text: gauge.note
            elide: Text.ElideRight
            font.pixelSize: Theme.system.labelSize
            color: Colors.outline
        }
    }

    // ---- repo ----
    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.spacing.md

        Text {
            text: DevWatch.tracked ? "account_tree" : "folder_off"
            font.family: Theme.font.icons
            font.pixelSize: Theme.button.iconSize
            color: DevWatch.tracked ? Colors.primary : Colors.outline
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            Words {
                Layout.fillWidth: true
                text: DevWatch.tracked ? DevWatch.repo
                    : DevWatch.dir !== "" ? "Not a git repo" : "No session"
                elide: Text.ElideRight
                font.weight: Font.DemiBold
            }

            Words {
                Layout.fillWidth: true
                visible: DevWatch.tracked
                text: {
                    const bits = [DevWatch.branch];
                    if (DevWatch.dirty > 0) bits.push(DevWatch.dirty + " changed");
                    if (DevWatch.ahead > 0) bits.push("↑" + DevWatch.ahead);
                    if (DevWatch.behind > 0) bits.push("↓" + DevWatch.behind);
                    if (DevWatch.dirty === 0 && DevWatch.ahead === 0 && DevWatch.behind === 0)
                        bits.push("clean");
                    return bits.join(" · ");
                }
                elide: Text.ElideRight
                font.pixelSize: Theme.font.small
                color: DevWatch.dirty > 0 ? Colors.tertiary : Colors.textOnSurfaceVariant
            }
        }

        // ---- last CI run ----
        RowLayout {
            visible: DevWatch.ciStatus !== ""
            spacing: Theme.spacing.xs

            Text {
                text: DevWatch.ciIcon
                font.family: Theme.font.icons
                font.pixelSize: Theme.button.iconSize
                color: DevWatch.ciStatus === "success" ? Colors.primary
                    : DevWatch.ciStatus === "failure" ? Colors.errorColor
                    : Colors.tertiary
            }

            Words {
                text: DevWatch.ciStatus
                font.pixelSize: Theme.font.small
                font.weight: Font.DemiBold
                color: DevWatch.ciStatus === "failure" ? Colors.errorColor : Colors.textOnSurfaceVariant
            }
        }
    }

    // ---- listening ports ----
    ColumnLayout {
        Layout.fillWidth: true
        spacing: Theme.spacing.xs

        Words {
            quiet: true
            text: "Listening"
            font.weight: Font.DemiBold
        }

        Flow {
            Layout.fillWidth: true
            spacing: Theme.spacing.xs

            Repeater {
                model: DevWatch.ports

                Rectangle {
                    required property var modelData

                    implicitWidth: portLabel.implicitWidth + Theme.spacing.md * 2
                    implicitHeight: 24
                    radius: height / 2
                    color: Colors.surfaceContainer

                    Words {
                        id: portLabel
                        anchors.centerIn: parent
                        text: parent.modelData.process !== ""
                            ? parent.modelData.port + " " + parent.modelData.process
                            : parent.modelData.port
                        font.pixelSize: Theme.font.small
                    }
                }
            }
        }

        Words {
            visible: DevWatch.ports.length === 0
            text: "Nothing listening"
            font.pixelSize: Theme.font.small
            color: Colors.outline
        }
    }

    // ---- machine ----
    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: Theme.spacing.xs
        spacing: Theme.spacing.sm

        Text {
            text: "monitor_heart"
            font.family: Theme.font.icons
            font.pixelSize: Theme.button.iconSize
            color: cpuLoad.high ? Colors.errorColor : Colors.primary
        }

        Words {
            id: cpuLoad

            readonly property bool high: SystemStats.cpu >= Theme.system.high

            text: Math.round(SystemStats.cpu * 100) + "%"
            font.pixelSize: Theme.font.large
            font.weight: Font.Bold
            font.features: { "tnum": 1 }
            color: high ? Colors.errorColor : Colors.textOnSurface
        }

        Item { Layout.fillWidth: true }

        Words {
            Layout.maximumWidth: 220
            text: SystemStats.cpuName
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideRight
            font.pixelSize: Theme.font.small
            color: Colors.outline
        }
    }

    // Load over the last half minute — the one readout that tells you
    // whether a build is still climbing or already past its peak.
    Row {
        id: graph
        Layout.fillWidth: true
        Layout.preferredHeight: Theme.system.graphHeight
        spacing: 2
        readonly property real most: Math.max(Theme.system.graphFloor, ...SystemStats.cpuHistory)
        Repeater {
            model: SystemStats.historyLength
            Item {
                required property int index
                readonly property real load: SystemStats.cpuHistory[index - (SystemStats.historyLength - SystemStats.cpuHistory.length)] ?? 0
                width: (graph.width + graph.spacing) / SystemStats.historyLength - graph.spacing; height: graph.height
                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width; height: Math.max(2, parent.load / graph.most * parent.height); radius: 1
                    color: parent.load >= Theme.system.high ? Colors.errorColor : Colors.primary
                    opacity: 0.25 + 0.75 * index / SystemStats.historyLength
                    readonly property int index: parent.index
                }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.spacing.lg

        Gauge {
            label: "RAM"
            value: SystemStats.mem
            note: root.gib(SystemStats.memUsed) + " / " + root.gib(SystemStats.memTotal) + " GB"
        }

        Gauge {
            label: "GPU"
            value: SystemStats.gpuLoad
            note: SystemStats.activeGpuName
        }

        Gauge {
            label: "DISK"
            value: SystemStats.disk
            note: root.gib(SystemStats.diskTotal - SystemStats.diskUsed) + " GB free"
        }

        // Only when there is swap to speak of — on a machine without any
        // an empty bar is just a lie with a label on it.
        Gauge {
            visible: SystemStats.swapTotal > 0
            label: "SWAP"
            value: SystemStats.swapTotal > 0 ? SystemStats.swapUsed / SystemStats.swapTotal : 0
            note: root.gib(SystemStats.swapTotal) + " GB"
        }
    }

    // Thermals and throughput, on one line. Each entry drops out when the
    // machine has no sensor for it rather than reading zero.
    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.spacing.lg

        MiniStat {
            icon: "thermostat"
            value: Math.round(SystemStats.cpuTemp) + "°"
            valueWidth: 42
            muted: SystemStats.cpuTemp < 85
        }

        MiniStat {
            visible: SystemStats.useNvidia && SystemStats.nvidiaTemp > 0
            icon: "developer_board"
            value: Math.round(SystemStats.nvidiaTemp) + "°"
            valueWidth: 42
        }

        MiniStat {
            visible: SystemStats.nvmeTemp > 0
            icon: "hard_drive"
            value: Math.round(SystemStats.nvmeTemp) + "°"
            valueWidth: 42
        }

        MiniStat {
            visible: SystemStats.cpuFanRpm > 0
            icon: "mode_fan"
            value: SystemStats.cpuFanRpm + ""
            valueWidth: 50
        }

        MiniStat {
            visible: SystemStats.gpuFanRpm > 0
            icon: "toys_fan"
            value: SystemStats.gpuFanRpm + ""
            valueWidth: 50
        }

        Item { Layout.fillWidth: true }

        MiniStat {
            icon: "download"
            value: root.speed(SystemStats.netDown)
            valueWidth: 76
        }
    }

    Item { Layout.fillHeight: true }
}
