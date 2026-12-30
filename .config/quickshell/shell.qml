//@ pragma UseQApplication

import QtQuick
import Quickshell
import Quickshell.Wayland
import "./config"
import "./ipc"
import "./services"
import "./modules/bar"
import "./modules/home"
import "./modules/launcher"
import "./modules/notifications"
import "./modules/osd"
import "./modules/playground"
import "./modules/switcher"

ShellRoot {
    id: root

    Ipc {}

    Bar {}

    // Persistent 1x1 click-through surface for Wayland IdleInhibitor (Caffeine).
    // Lives outside lazy-loaded panels so closing HomePanel or hiding the Bar keeps awake active,
    // and uses Variants so it holds zero surfaces while inactive and survives
    // monitor disconnect/reconnect when active.
    Variants {
        model: {
            if (!CaffeineService.active) return [];
            const list = Quickshell.screens;
            for (let i = 0; i < list.length; i++) {
                const s = list[i];
                if (s && s.name && s.name.length > 0 && s.name !== "FALLBACK") {
                    return [s];
                }
            }
            return [];
        }

        delegate: PanelWindow {
            id: caffeineWindow
            required property var modelData

            screen: modelData
            color: "transparent"
            implicitWidth: 1
            implicitHeight: 1

            WlrLayershell.namespace: "qs-caffeine-anchor"
            WlrLayershell.layer: WlrLayer.Background
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            mask: Region {}

            IdleInhibitor {
                window: caffeineWindow
                enabled: CaffeineService.active
            }
        }
    }

    // Keep HomePanel mounted during its close animation, unloading atomically via homeCloseFinished
    // (fallback timer guarantees cleanup even if closeAnim is interrupted).
    property bool _homeMounted: false

    Timer {
        id: homeUnloadTimer
        interval: 380
        repeat: false
        onTriggered: {
            if (!HostConfig.homeVisible) {
                HostConfig.homeIslandMorphed = false;
                root._homeMounted = false;
            }
        }
    }

    Connections {
        target: HostConfig
        function onHomeVisibleChanged() {
            if (HostConfig.homeVisible) {
                homeUnloadTimer.stop();
                root._homeMounted = true;
            } else if (root._homeMounted) {
                homeUnloadTimer.restart();
            }
        }
        function onHomeCloseFinished() {
            if (!HostConfig.homeVisible) {
                homeUnloadTimer.stop();
                HostConfig.homeIslandMorphed = false;
                root._homeMounted = false;
            }
        }
    }

    LazyLoader {
        active: root._homeMounted
        HomePanel {}
    }

    // Keep LauncherPanel mounted during its close animation, unloading atomically via launcherCloseFinished
    property bool _launcherMounted: false

    Timer {
        id: launcherUnloadTimer
        interval: 300
        repeat: false
        onTriggered: {
            if (!HostConfig.launcherVisible) {
                root._launcherMounted = false;
            }
        }
    }

    Connections {
        target: HostConfig
        function onLauncherVisibleChanged() {
            if (HostConfig.launcherVisible) {
                launcherUnloadTimer.stop();
                root._launcherMounted = true;
            } else if (root._launcherMounted) {
                launcherUnloadTimer.restart();
            }
        }
        function onLauncherCloseFinished() {
            if (!HostConfig.launcherVisible) {
                launcherUnloadTimer.stop();
                root._launcherMounted = false;
            }
        }
    }

    LazyLoader {
        active: root._launcherMounted
        LauncherPanel {}
    }

    LazyLoader {
        active: OsdService.hasItems
        OsdOverlay { side: "right" }
    }

    LazyLoader {
        active: OsdService.hasLeftItems
        OsdOverlay { side: "left" }
    }

    LazyLoader {
        active: NotificationStore.hasToasts
        NotificationToastOverlay {}
    }

    LazyLoader {
        active: SwitcherService.open
        SwitcherPanel {}
    }

    LazyLoader {
        active: HostConfig.playgroundVisible
        GlassPlayground {}
    }
}
