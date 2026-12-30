import QtQuick
import QtQuick.Layouts
import "../../../config"
import "../../../components"
import "../../../services"

GlassPopover {
    id: root

    property string pendingAction: ""
    property string pressedKeyAction: ""

    readonly property var actions: [
        { key: "1", id: "lock",     label: "Lock Screen", icon: "lock",               destructive: false },
        { key: "2", id: "suspend",  label: "Suspend",     icon: "bedtime",            destructive: false },
        { key: "3", id: "logout",   label: "Log Out",     icon: "logout",             destructive: true  },
        { key: "4", id: "reboot",   label: "Reboot",      icon: "restart_alt",        destructive: true  },
        { key: "5", id: "poweroff", label: "Shut Down",   icon: "power_settings_new", destructive: true  }
    ]

    surfaceName: "popover-session"
    popoverWidth: 206

    onOpenChanged: {
        if (open) {
            Qt.callLater(() => {
                if (root.open) sessionKeys.forceActiveFocus();
            });
        } else {
            pendingAction = "";
            pressedKeyAction = "";
            confirmResetTimer.stop();
        }
    }

    Timer {
        id: confirmResetTimer
        interval: 4000
        repeat: false
        onTriggered: root.pendingAction = ""
    }

    function actionIndexForKey(key: int): int {
        if (key === Qt.Key_1) return 0;
        if (key === Qt.Key_2) return 1;
        if (key === Qt.Key_3) return 2;
        if (key === Qt.Key_4) return 3;
        if (key === Qt.Key_5) return 4;
        return -1;
    }

    function triggerAction(actionId: string, destructive: bool): void {
        if (destructive && pendingAction !== actionId) {
            pendingAction = actionId;
            confirmResetTimer.restart();
            return;
        }
        pendingAction = "";
        pressedKeyAction = "";
        confirmResetTimer.stop();
        root.dismissRequested();

        if (actionId === "lock") PowerService.lock();
        else if (actionId === "suspend") PowerService.suspend();
        else if (actionId === "logout") PowerService.logout();
        else if (actionId === "reboot") PowerService.reboot();
        else if (actionId === "poweroff") PowerService.poweroff();
    }

    function gradientStartFor(actionId: string): color {
        if (actionId === "lock") return Theme.primary;
        if (actionId === "suspend") return Theme.tertiary;
        if (actionId === "logout") return Theme.secondary;
        if (actionId === "reboot") return "#f59e0b";
        return Theme.error;
    }

    function gradientEndFor(actionId: string): color {
        if (actionId === "lock") return Theme.secondary;
        if (actionId === "suspend") return Theme.primary;
        if (actionId === "logout") return Theme.tertiary;
        if (actionId === "reboot") return "#f97316";
        return "#ff4d6d";
    }

    ColumnLayout {
        id: sessionKeys
        width: parent.width
        spacing: 6
        focus: root.open

        Keys.onEscapePressed: root.dismissRequested()

        Keys.onPressed: (event) => {
            if (event.isAutoRepeat) return;
            const idx = root.actionIndexForKey(event.key);
            if (idx >= 0) {
                root.pressedKeyAction = root.actions[idx].id;
                event.accepted = true;
            }
        }

        Keys.onReleased: (event) => {
            if (event.isAutoRepeat) return;
            const idx = root.actionIndexForKey(event.key);
            if (idx >= 0) {
                const act = root.actions[idx];
                if (root.pressedKeyAction === act.id) {
                    root.pressedKeyAction = "";
                    root.triggerAction(act.id, act.destructive);
                }
                event.accepted = true;
            }
        }

        Repeater {
            model: root.actions

            delegate: Item {
                id: actionRow
                required property var modelData
                readonly property bool isConfirming: root.pendingAction === modelData.id
                readonly property bool isKeyPressed: root.pressedKeyAction === modelData.id
                readonly property bool isHovered: rowMouse.containsMouse
                readonly property bool isLit: isHovered || isKeyPressed
                readonly property color gStart: root.gradientStartFor(modelData.id)
                readonly property color gEnd: root.gradientEndFor(modelData.id)

                Layout.fillWidth: true
                implicitHeight: 36

                scale: (isKeyPressed || rowMouse.pressed) ? 0.98 : 1.0
                Behavior on scale {
                    NumberAnimation { duration: 90; easing.type: Easing.OutCubic }
                }

                // Idle glass row backing
                Rectangle {
                    anchors.fill: parent
                    radius: Constants.radiusSm
                    color: Theme.glassControlFill
                }

                // GPU-antialiased colored gradient that lights up on hover, key-hold, or confirm
                Rectangle {
                    anchors.fill: parent
                    radius: Constants.radiusSm
                    opacity: actionRow.isConfirming
                        ? (Theme.isLight ? 0.88 : 0.62)
                        : (actionRow.isKeyPressed
                            ? (Theme.isLight ? 0.56 : 0.50)
                            : (actionRow.isHovered ? (Theme.isLight ? 0.34 : 0.32) : 0.0))

                    Behavior on opacity {
                        NumberAnimation { duration: 130; easing.type: Easing.OutCubic }
                    }

                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: actionRow.gStart }
                        GradientStop { position: 1.0; color: actionRow.gEnd }
                    }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 8
                    spacing: 9

                    Icon {
                        icon: actionRow.isConfirming ? "warning" : modelData.icon
                        size: 17
                        filled: actionRow.isConfirming || actionRow.isLit
                        color: actionRow.isConfirming
                            ? "#ffffff"
                            : (actionRow.isLit
                                ? actionRow.gStart
                                : (modelData.id === "poweroff" ? Theme.error : Theme.textOnSurfaceVariant))
                    }

                    Text {
                        text: actionRow.isConfirming ? ("Confirm " + modelData.label + "?") : modelData.label
                        color: actionRow.isConfirming ? "#ffffff" : Theme.textOnSurface
                        font.family: Constants.fontSans
                        font.pixelSize: Constants.fontSizeSm
                        font.weight: actionRow.isConfirming ? Font.DemiBold : Font.Medium
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    // Clearer keycap badge (1-5)
                    Rectangle {
                        width: 20
                        height: 20
                        radius: 5
                        color: actionRow.isConfirming
                            ? Theme.alpha("#ffffff", 0.28)
                            : (Theme.isLight
                                ? Theme.alpha("#ffffff", actionRow.isLit ? 0.78 : 0.56)
                                : Theme.alpha("#ffffff", actionRow.isLit ? 0.28 : 0.14))
                        border.width: 1
                        border.color: actionRow.isConfirming
                            ? Theme.alpha("#ffffff", 0.55)
                            : (Theme.isLight
                                ? Theme.alpha("#0d1220", actionRow.isKeyPressed ? 0.26 : 0.14)
                                : Theme.alpha("#ffffff", actionRow.isKeyPressed ? 0.42 : 0.22))

                        Behavior on color {
                            ColorAnimation { duration: Constants.animFast }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: modelData.key
                            color: actionRow.isConfirming ? "#ffffff" : Theme.textOnSurface
                            font.family: Constants.fontMono
                            font.pixelSize: Constants.fontSizeXs - 1
                            font.weight: Font.DemiBold
                        }
                    }
                }

                MouseArea {
                    id: rowMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.triggerAction(modelData.id, modelData.destructive)
                }
            }
        }
    }
}
