//@ pragma UseQApplication
import Quickshell
import qs.services
import qs.widgets.bar.notch
import qs.widgets.cheatsheet
import qs.widgets.nex
import qs.widgets.screenshot
import qs.widgets.wallpaper

ShellRoot {
    // First what you see at login, so the desktop is there at once
    Backdrop {}
    Taskbar {}
    NotchView {}

    // Then, in the background, everything that waits to be called
    LazyLoader {
        activeAsync: true

        Scope {
            // Services only start when something mentions them, and these have shortcuts of their own
            readonly property var awake: [Warmup.started, Settings.ready, HyprConfig.monitors, Lock.wanted, Launcher.query, Wallpaper.files, Screenshot.busy, Recorder.recording, NetNotify.ready,
                Rewind.ready, Xray.ready, Cutout.ready, Faders.ready, Beam.ready, Versus.ready, Strata.ready, Singularity.ready, Melt.ready, Atrium.ready,
                Metropolis.ready, Cosmos.ready, Nexus.ready]

            PopupsView {}
            NotificationToasts {}
            OsdView {}
            IndexLauncher {}
            TaskViewView {}
            SwitcherView {}
            SnapOverlay {}
            Freeze {}
            LockView {}
            RevealView {}

            RewindView {}
            BeamView {}
            VersusView {}
            Variants { model: Monitors.keys; StrataView {} }
            Variants { model: Monitors.keys; SingularityView {} }
            Variants { model: Monitors.keys; MeltView {} }
            Variants { model: Monitors.keys; AtriumView {} }
            Variants { model: Monitors.keys; MetropolisView {} }
            Variants { model: Monitors.keys; CosmosView {} }
            Variants { model: Monitors.keys; NexusView {} }

            // one on every monitor, always there
            Variants { model: Quickshell.screens; CheatsheetWindow {} }
            Variants { model: Quickshell.screens; FadersView { required property ShellScreen modelData; screen: modelData } }
            Variants { model: Quickshell.screens; CutoutView { required property ShellScreen modelData; screen: modelData } }
            Variants { model: Quickshell.screens; XrayView { required property ShellScreen modelData; screen: modelData } }
        }
    }
}
