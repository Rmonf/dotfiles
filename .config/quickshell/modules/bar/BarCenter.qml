import QtQuick
import QtQuick.Layouts
import "../../config"
import "../../components"
import "../../services"

RowLayout {
    id: root

    readonly property string barSection: "center"
    property real sidePillsOpacity: 1.0
    spacing: 6

    // Date pill (dd/MM)
    BarPill {
        widgetId: "date"
        text: TimeService.dateShort
        mono: true
        interactive: false
        horizontalPadding: 9
        opacity: root.sidePillsOpacity
    }

    // Label-less 6-dot workspace capsule (constant width invariant: zero horizontal snap)
    Item {
        id: workspaceCapsule

        readonly property int wsCount: HyprlandService.persistentIds.length
        readonly property int inactiveSlot: 8
        readonly property int activeSlot: 22
        readonly property int dotSpacing: 5
        readonly property int fixedTrackWidth: (wsCount - 1) * inactiveSlot + activeSlot + (wsCount - 1) * dotSpacing

        implicitHeight: 26
        implicitWidth: fixedTrackWidth + 18

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: wsWheelArea.containsMouse ? Theme.glassControlHover : Theme.glassControlFill

            Behavior on color {
                ColorAnimation { duration: Constants.animFast }
            }
        }

        // Scratchpad (special:magic) inverted-glass aura pill expanding beneath all 6 dots
        Rectangle {
            id: scratchGradRect
            anchors.centerIn: parent
            height: 18
            width: HyprlandService.specialActive ? (parent.width - 8) : 0
            radius: height * 0.5
            opacity: HyprlandService.specialActive ? 1.0 : 0.0
            visible: opacity > 0.005

            Behavior on width {
                NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
            }
            Behavior on opacity {
                NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
            }

            readonly property color scratchStart: Theme.alpha(
                Theme.inverseSurface,
                Theme.isLight ? 0.24 : 0.16
            )
            readonly property color scratchEnd: Theme.alpha(
                Theme.mixColor(Theme.inverseSurface, Theme.tertiary, 0.36),
                Theme.isLight ? 0.30 : 0.24
            )
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: scratchGradRect.scratchStart }
                GradientStop { position: 1.0; color: scratchGradRect.scratchEnd }
            }
        }

        // Shared clock of the urgent halos: 30 Hz at most, and only while one is on screen
        property real pulseNow: 0
        Timer {
            interval: 34
            repeat: true
            running: root.visible && HyprlandService.workspaceStates.some(ws => ws.urgent)
            onTriggered: workspaceCapsule.pulseNow = Date.now()
        }

        WheelStepper { id: wsStepper }

        MouseArea {
            id: wsWheelArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.RightButton
            onClicked: HyprlandService.toggleSpecial()
            onWheel: (wheel) => {
                const n = wsStepper.steps(wheel);
                if (n === 0) return;
                const cur = HyprlandService.focusedWorkspaceId;
                const target = Math.max(1, Math.min(workspaceCapsule.wsCount, cur - n));
                if (target !== cur) HyprlandService.switchWorkspace(target);
            }
        }

        Row {
            id: dotsRow
            anchors.centerIn: parent
            spacing: workspaceCapsule.dotSpacing

            Repeater {
                model: workspaceCapsule.wsCount

                delegate: Item {
                    required property int index

                    readonly property var ws: (HyprlandService.workspaceStates && index < HyprlandService.workspaceStates.length)
                        ? HyprlandService.workspaceStates[index]
                        : null
                    readonly property int wsId: ws ? ws.id : (index + 1)
                    readonly property bool isActive: wsId === HyprlandService.focusedWorkspaceId
                    readonly property bool isOccupied: ws ? ws.occupied : false
                    readonly property bool isUrgent: ws ? ws.urgent : false

                    // Constant-sum slot width: old (22 -> 9) and new (9 -> 22) cancel out to 0px drift
                    width: isActive ? workspaceCapsule.activeSlot : workspaceCapsule.inactiveSlot
                    height: 20

                    Behavior on width {
                        NumberAnimation { duration: 190; easing.type: Easing.OutCubic }
                    }

                    Item {
                        id: dotWrap
                        x: 0
                        y: (parent.height - height) * 0.5
                        width: parent.width
                        height: 8
                        scale: (!isActive && dotMouse.containsMouse) ? 1.18 : 1.0

                        Behavior on scale {
                            NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
                        }

                        // Soft breathing halo behind urgent/attention dots (0 GPU cost when idle)
                        Rectangle {
                            id: urgentHalo
                            anchors.centerIn: parent
                            width: 8
                            height: 8
                            radius: width * 0.5
                            color: Theme.error
                            visible: pulsing

                            readonly property bool pulsing: isUrgent && !isActive
                            property real startedAt: 0
                            onPulsingChanged: startedAt = Date.now()

                            // 1100 ms pulse + 450 ms rest: scale OutCubic, opacity in (220 ms OutQuad) and out (880 ms InQuad)
                            readonly property real t: pulsing ? Math.max(0, workspaceCapsule.pulseNow - startedAt) % 1550 : 0
                            scale: 1.0 + 0.85 * (1 - Math.pow(1 - Math.min(1, t / 1100), 3))
                            opacity: {
                                if (t >= 1100) return 0.0;
                                const u = t < 220 ? 1 - t / 220 : (t - 220) / 880;
                                return 0.52 * (1 - u * u);
                            }
                        }

                        // Inactive / urgent dot (fades completely to 0 when active so zero dark edge bleeds)
                        Rectangle {
                            anchors.fill: parent
                            radius: 4
                            opacity: isActive ? 0.0 : 1.0
                            color: {
                                if (isUrgent) return Theme.error;
                                if (dotMouse.containsMouse) return Theme.textOnSurface;
                                if (isOccupied) return Theme.alpha(Theme.textOnSurface, 0.80);
                                return Theme.alpha(Theme.textOnSurface, 0.30);
                            }

                            Behavior on opacity {
                                NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                            }
                            Behavior on color {
                                ColorAnimation { duration: 160 }
                            }
                        }

                        // Active gradient pill (native rounded Rectangle, zero offscreen FBO)
                        Rectangle {
                            anchors.fill: parent
                            radius: 4
                            opacity: isActive ? 1.0 : 0.0
                            visible: opacity > 0.005

                            Behavior on opacity {
                                NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                            }

                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop {
                                    position: 0.0
                                    color: Theme.isLight ? Theme.mixColor(Theme.primary, "#ffffff", 0.22) : Theme.primary
                                }
                                GradientStop {
                                    position: 1.0
                                    color: Theme.isLight ? Theme.mixColor(Theme.tertiary, "#ffffff", 0.22) : Theme.tertiary
                                }
                            }
                        }
                    }

                    MouseArea {
                        id: dotMouse
                        anchors.fill: parent
                        anchors.margins: -3
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: HyprlandService.switchWorkspace(parent.wsId)
                    }
                }
            }

        }
    }

    // Clock pill (HH:MM)
    BarPill {
        widgetId: "clock"
        text: TimeService.timeShort
        mono: true
        interactive: false
        horizontalPadding: 9
        opacity: root.sidePillsOpacity
    }
}
