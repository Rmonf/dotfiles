import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../config"
import "../../components"
import "./popovers"

Scope {
    id: barScope

    readonly property int barHeight: 34
    readonly property int topMargin: 6
    readonly property int shadowSpread: 6
    readonly property int centeredSideMargin: 220
    readonly property int islandSideMargin: 16
    readonly property int sectionPadding: 6
    readonly property real barRadius: Math.min(HostConfig.glassCornerRadius, barHeight * 0.5)
    readonly property bool isIslands: HostConfig.barMode === "islands"
    readonly property bool barReady: HostConfig.ready && Theme.ready
    readonly property int windowHeight: barHeight + shadowSpread * 2
    readonly property int islandEdgeOffset: Math.max(0, islandSideMargin - shadowSpread)

    readonly property var validScreens: {
        const out = [];
        const list = Quickshell.screens;
        for (let i = 0; i < list.length; i++) {
            const s = list[i];
            if (s && s.name && s.name.length > 0 && s.name !== "FALLBACK") {
                out.push(s);
            }
        }
        return out;
    }

    onValidScreensChanged: {
        if (validScreens.length === 0) {
            HostConfig.closePopovers();
        }
    }

    readonly property var activeBarWindows: {
        const list = [];
        const insts = screenVariants.instances;
        if (insts) {
            for (let i = 0; i < insts.length; i++) {
                const sb = insts[i];
                const wins = sb ? sb.barWindows : null;
                if (wins) {
                    for (let j = 0; j < wins.length; j++) {
                        if (wins[j]) list.push(wins[j]);
                    }
                }
            }
        }
        return list;
    }

    // Per-screen bar instances keyed by valid Wayland outputs (excluding Qt placeholder ""
    // and Hyprland's transient "FALLBACK" output) so bars tear down cleanly on monitor
    // disconnect and recreate automatically on reconnect.
    Variants {
        id: screenVariants
        model: barScope.validScreens

        delegate: Scope {
            id: screenBar
            required property var modelData

            // Recovery guard if the compositor closes a layer surface without removing
            // the ShellScreen (e.g. DPMS or output reconfigure races).
            property bool _recovering: false
            property int _recoveryAttempts: 0

            readonly property bool barWanted: barScope.barReady && HostConfig.barVisible
            onBarWantedChanged: {
                // Hiding cancels any pending retry, so showing the bar again is always immediate
                recoveryTimer.stop();
                recoveryResetTimer.stop();
                _recoveryAttempts = 0;
                _recovering = false;
            }

            readonly property bool barActive: barWanted
                && !screenBar._recovering
                && screenBar.modelData !== null

            readonly property var barWindows: {
                const list = [];
                if (centeredLoader.item) list.push(centeredLoader.item);
                if (islandLeftLoader.item) list.push(islandLeftLoader.item);
                if (islandCenterLoader.item) list.push(islandCenterLoader.item);
                if (islandRightLoader.item) list.push(islandRightLoader.item);
                return list;
            }

            // Retries never stop, but back off from 250 ms to 5 s while the compositor keeps refusing
            function _scheduleRecovery(): void {
                if (_recovering || !barWanted) return;
                recoveryTimer.interval = Math.min(5000, 250 * Math.pow(2, _recoveryAttempts));
                _recoveryAttempts += 1;
                _recovering = true;
                recoveryResetTimer.stop();
                recoveryTimer.restart();
            }

            function _noteConnected(): void {
                if (_recoveryAttempts > 0) {
                    recoveryResetTimer.restart();
                }
            }

            Timer {
                id: recoveryTimer
                interval: 250
                repeat: false
                onTriggered: screenBar._recovering = false
            }

            Timer {
                id: recoveryResetTimer
                interval: 3000
                repeat: false
                onTriggered: screenBar._recoveryAttempts = 0
            }

            // === MODE 1: Centered continuous floating bar (single PanelWindow, loaded only when active) ===
            LazyLoader {
                id: centeredLoader
                active: screenBar.barActive && !barScope.isIslands

                PanelWindow {
                    id: centeredWindow
                    screen: screenBar.modelData
                    color: "transparent"

                    onWindowConnected: screenBar._noteConnected()
                    onClosed: {
                        if (centeredLoader.active) screenBar._scheduleRecovery();
                    }

                    anchors {
                        top: true
                        left: true
                        right: true
                    }

                    margins {
                        top: 0
                        left: 0
                        right: 0
                    }

                    implicitHeight: barScope.windowHeight

                    WlrLayershell.namespace: Constants.glassNamespacePrefix + "bar"
                    WlrLayershell.layer: WlrLayer.Top
                    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                    WlrLayershell.exclusionMode: ExclusionMode.Normal
                    WlrLayershell.exclusiveZone: barScope.barHeight + barScope.topMargin

                    mask: Region {
                        Region { item: centeredSurface }
                    }

                    GlassSurface {
                        id: centeredSurface
                        x: Math.max(0, barScope.centeredSideMargin - barScope.shadowSpread)
                        y: 0
                        width: Math.max(480, centeredWindow.width - x * 2)
                        height: centeredWindow.height
                        radius: barScope.barRadius
                        shadowSpread: barScope.shadowSpread
                        bevelWidth: Math.min(HostConfig.glassBevelWidth, 12)

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.MiddleButton | Qt.RightButton
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.RightButton) HostConfig.toggleHome();
                                else HostConfig.toggleBar();
                            }
                        }

                        BarLeft {
                            anchors.left: parent.left
                            anchors.leftMargin: barScope.sectionPadding
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        BarCenter {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        BarRight {
                            anchors.right: parent.right
                            anchors.rightMargin: barScope.sectionPadding
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }
            }

            // === MODE 2: Three independent tight-fitting PanelWindows ===
            // Isolates media visualizer redraws & Hyprland blur strictly to the small left island (~8x fewer pixels).

            // Left Island (Media + Visualizer)
            LazyLoader {
                id: islandLeftLoader
                active: screenBar.barActive && barScope.isIslands

                PanelWindow {
                    id: islandLeftWin
                    screen: screenBar.modelData
                    color: "transparent"

                    onWindowConnected: screenBar._noteConnected()
                    onClosed: {
                        if (islandLeftLoader.active) screenBar._scheduleRecovery();
                    }

                    anchors {
                        top: true
                        left: true
                    }

                    margins {
                        top: 0
                        left: barScope.islandEdgeOffset
                    }

                    implicitWidth: Math.max(48, Math.ceil(leftContent.implicitWidth + (barScope.sectionPadding + barScope.shadowSpread) * 2))
                    implicitHeight: barScope.windowHeight

                    WlrLayershell.namespace: Constants.glassNamespacePrefix + "bar-left"
                    WlrLayershell.layer: WlrLayer.Top
                    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                    WlrLayershell.exclusionMode: ExclusionMode.Ignore

                    GlassSurface {
                        anchors.fill: parent
                        radius: barScope.barRadius
                        shadowSpread: barScope.shadowSpread
                        bevelWidth: Math.min(HostConfig.glassBevelWidth, 12)

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.MiddleButton | Qt.RightButton
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.RightButton) HostConfig.toggleHome();
                                else HostConfig.toggleBar();
                            }
                        }

                        BarLeft {
                            id: leftContent
                            anchors.centerIn: parent
                        }
                    }
                }
            }

            // Center Island (Date + Workspaces + Clock) — owns the single exclusiveZone for tiled windows
            LazyLoader {
                id: islandCenterLoader
                active: screenBar.barActive && barScope.isIslands

                PanelWindow {
                    id: islandCenterWin
                    screen: screenBar.modelData
                    color: "transparent"

                    onWindowConnected: screenBar._noteConnected()
                    onClosed: {
                        if (islandCenterLoader.active) screenBar._scheduleRecovery();
                    }

                    anchors {
                        top: true
                    }

                    margins {
                        top: 0
                    }

                    implicitWidth: {
                        const raw = Math.max(48, Math.ceil(centerContent.implicitWidth + (barScope.sectionPadding + barScope.shadowSpread) * 2));
                        return raw + (raw % 2);
                    }
                    implicitHeight: barScope.windowHeight

                    function _publishWidth(): void {
                        HostConfig.barCenterWidth = Math.max(120, implicitWidth - barScope.shadowSpread * 2);
                    }
                    Component.onCompleted: _publishWidth()
                    onImplicitWidthChanged: _publishWidth()

                    WlrLayershell.namespace: Constants.glassNamespacePrefix + "bar-center"
                    WlrLayershell.layer: WlrLayer.Top
                    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                    WlrLayershell.exclusionMode: ExclusionMode.Normal
                    WlrLayershell.exclusiveZone: barScope.barHeight + barScope.topMargin

                    GlassSurface {
                        anchors.fill: parent
                        visible: !HostConfig.homeIslandMorphed
                        radius: barScope.barRadius
                        shadowSpread: barScope.shadowSpread
                        bevelWidth: Math.min(HostConfig.glassBevelWidth, 12)

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.MiddleButton | Qt.RightButton
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.RightButton) HostConfig.toggleHome();
                                else HostConfig.toggleBar();
                            }
                        }

                        BarCenter {
                            id: centerContent
                            anchors.centerIn: parent
                        }
                    }
                }
            }

            // Right Island (Privacy + Notifications + Network + Volume + Session)
            LazyLoader {
                id: islandRightLoader
                active: screenBar.barActive && barScope.isIslands

                PanelWindow {
                    id: islandRightWin
                    screen: screenBar.modelData
                    color: "transparent"

                    onWindowConnected: screenBar._noteConnected()
                    onClosed: {
                        if (islandRightLoader.active) screenBar._scheduleRecovery();
                    }

                    anchors {
                        top: true
                        right: true
                    }

                    margins {
                        top: 0
                        right: barScope.islandEdgeOffset
                    }

                    implicitWidth: Math.max(48, Math.ceil(rightContent.implicitWidth + (barScope.sectionPadding + barScope.shadowSpread) * 2))
                    implicitHeight: barScope.windowHeight

                    WlrLayershell.namespace: Constants.glassNamespacePrefix + "bar-right"
                    WlrLayershell.layer: WlrLayer.Top
                    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                    WlrLayershell.exclusionMode: ExclusionMode.Ignore

                    GlassSurface {
                        anchors.fill: parent
                        radius: barScope.barRadius
                        shadowSpread: barScope.shadowSpread
                        bevelWidth: Math.min(HostConfig.glassBevelWidth, 12)

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.MiddleButton | Qt.RightButton
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.RightButton) HostConfig.toggleHome();
                                else HostConfig.toggleBar();
                            }
                        }

                        BarRight {
                            id: rightContent
                            anchors.centerIn: parent
                        }
                    }
                }
            }
        }
    }

    // Inline Liquid Glass popovers aligned with their section's outer bar border (or centered)
    BarPopovers {
        popoverTopOffset: barScope.barHeight + barScope.topMargin + 8
        barEdgeMargin: barScope.isIslands ? barScope.islandSideMargin : barScope.centeredSideMargin
        barWindows: barScope.activeBarWindows
    }
}
