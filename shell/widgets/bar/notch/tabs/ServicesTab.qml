import QtQuick
import QtQuick.Layouts
import qs.components
import qs.services
import qs.theme
import qs.widgets.nex

// Status of the things that carry your traffic. Moved here wholesale from
// the old top-right hover corner, which is gone — one place per job.
ColumnLayout {
    id: root

    property bool active: false

    onActiveChanged: if (active) {
        Vpn.refresh();
        NetworkDns.refresh();
    }

    spacing: Theme.spacing.md

    // ---- VPN ----
    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.spacing.md

        Text {
            text: Vpn.connected ? "vpn_lock" : "vpn_key_off"
            font.family: Theme.font.icons
            font.pixelSize: Theme.button.iconSize
            color: Vpn.connected ? Colors.primary : Colors.textOnSurfaceVariant
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            Words {
                text: "Tailscale"
                font.weight: Font.DemiBold
            }

            Words {
                quiet: true
                text: Vpn.busy ? "Working…" : Vpn.connected ? "Connected" : "Off"
            }
        }

        LSwitch {
            checked: Vpn.connected
            onToggled: Vpn.toggle()
        }
    }

    // ---- DNS ----
    ColumnLayout {
        Layout.fillWidth: true
        spacing: Theme.spacing.xs

        RowLayout {
            Layout.fillWidth: true

            Words {
                quiet: true
                Layout.fillWidth: true
                text: "DNS"
                font.weight: Font.DemiBold
            }

            Words {
                text: NetworkDns.connection !== "" ? NetworkDns.connection : "no connection"
                elide: Text.ElideRight
                Layout.maximumWidth: 160
                font.pixelSize: Theme.font.small
                color: Colors.outline
            }
        }

        Choice {
            Layout.fillWidth: true
            enabled: NetworkDns.connection !== "" && !NetworkDns.busy
            options: NetworkDns.presets.map(p => p.name)
            currentIndex: NetworkDns.presets.findIndex(p => p.key === NetworkDns.currentPreset)
            onSelected: index => NetworkDns.apply(NetworkDns.presets[index].key)
        }
    }

    // ---- link ----
    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.spacing.lg

        MiniStat {
            icon: Ethernet.connected ? "lan" : Wifi.connected ? "wifi" : "wifi_off"
            value: Ethernet.connected ? "Wired" : Wifi.connected ? Wifi.ssid : "Offline"
            valueWidth: 120
            iconSize: Theme.button.iconSize
            valueSize: Theme.font.normal
            muted: false
        }

        Item { Layout.fillWidth: true }

        MiniStat {
            icon: "swap_vert"
            value: SystemStats.netDown >= 1e6
                ? (SystemStats.netDown / 1e6).toFixed(1) + " MB/s"
                : Math.round(SystemStats.netDown / 1e3) + " kB/s"
            valueWidth: 80
            iconSize: Theme.button.iconSize
            valueSize: Theme.font.normal
            muted: false
        }
    }

    Item { Layout.fillHeight: true }
}
