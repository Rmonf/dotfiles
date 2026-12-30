import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import "../../../config"
import "../../../components"
import "../../../services"
import "../../notifications"

GlassPopover {
    id: root

    surfaceName: "popover-notifications"
    popoverWidth: 316
    smoothHeight: true

    property real clockNowMs: Date.now()

    onOpenChanged: {
        if (open) {
            clockNowMs = Date.now();
            if (NotificationStore.unreadCount > 0) {
                NotificationStore.clearUnread();
            }
            NotificationStore.dismissAllToasts();
        }
    }

    ColumnLayout {
        width: parent.width
        spacing: Constants.spaceMd

        // Header
        RowLayout {
            Layout.fillWidth: true
            spacing: Constants.spaceSm

            Icon {
                icon: NotificationStore.bellIcon
                size: 18
                filled: true
                color: Theme.primary
            }

            Text {
                text: "Notifications"
                color: Theme.textOnSurface
                font.family: Constants.fontSans
                font.pixelSize: Constants.fontSizeMd
                font.weight: Font.DemiBold
            }

            Rectangle {
                visible: NotificationStore.historyCount > 0
                implicitWidth: Math.max(20, badgeText.implicitWidth + 10)
                implicitHeight: 18
                radius: 9
                color: Theme.alpha(Theme.primary, Theme.isLight ? 0.16 : 0.22)

                Text {
                    id: badgeText
                    anchors.centerIn: parent
                    text: String(NotificationStore.historyCount)
                    color: Theme.primary
                    font.family: Constants.fontMono
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                }
            }

            Item { Layout.fillWidth: true }

            // Subtle Clear All action
            Item {
                visible: NotificationStore.historyCount > 0
                implicitWidth: clearLabel.implicitWidth + 14
                implicitHeight: 24

                Rectangle {
                    anchors.fill: parent
                    radius: 12
                    color: clearMouse.containsMouse ? Theme.glassControlHover : Theme.glassControlFill
                    Behavior on color { ColorAnimation { duration: 110 } }
                }

                Text {
                    id: clearLabel
                    anchors.centerIn: parent
                    text: "Clear"
                    color: clearMouse.containsMouse ? Theme.textOnSurface : Theme.textOnSurfaceVariant
                    font.family: Constants.fontSans
                    font.pixelSize: Constants.fontSizeXs
                    font.weight: Font.Medium
                }

                MouseArea {
                    id: clearMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: NotificationStore.clearHistory()
                }
            }
        }

        // Tactile DND row with GPU-antialiased gradient lighting up on hover / active
        Item {
            id: dndRow
            readonly property bool isHovered: dndMouse.containsMouse
            readonly property bool isActive: NotificationStore.dnd

            Layout.fillWidth: true
            implicitHeight: 36

            scale: dndMouse.pressed ? 0.98 : 1.0
            Behavior on scale {
                NumberAnimation { duration: 90; easing.type: Easing.OutCubic }
            }

            Rectangle {
                anchors.fill: parent
                radius: Constants.radiusSm
                color: Theme.glassControlFill
            }

            Rectangle {
                anchors.fill: parent
                radius: Constants.radiusSm
                opacity: dndRow.isActive
                    ? (dndRow.isHovered ? (Theme.isLight ? 0.36 : 0.38) : (Theme.isLight ? 0.26 : 0.28))
                    : (dndRow.isHovered ? (Theme.isLight ? 0.20 : 0.22) : 0.0)
                visible: opacity > 0.005

                Behavior on opacity {
                    NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                }

                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: Theme.primary }
                    GradientStop { position: 1.0; color: Theme.tertiary }
                }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 10

                Icon {
                    icon: "do_not_disturb_on"
                    size: 17
                    filled: dndRow.isActive || dndRow.isHovered
                    color: (dndRow.isActive || dndRow.isHovered) ? Theme.primary : Theme.textOnSurfaceVariant
                }

                Text {
                    text: "Do Not Disturb"
                    color: Theme.textOnSurface
                    font.family: Constants.fontSans
                    font.pixelSize: Constants.fontSizeSm
                    font.weight: dndRow.isActive ? Font.DemiBold : Font.Medium
                    Layout.fillWidth: true
                }

                Text {
                    text: dndRow.isActive ? "On" : "Off"
                    color: dndRow.isActive ? Theme.primary : Theme.textOnSurfaceVariant
                    font.family: Constants.fontSans
                    font.pixelSize: Constants.fontSizeXs
                    font.weight: Font.DemiBold
                }
            }

            MouseArea {
                id: dndMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: NotificationStore.toggleDnd()
            }
        }

        // Recent notifications scrollable list
        ClippingRectangle {
            visible: NotificationStore.historyCount > 0
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(268, Math.max(60, popoverList.contentHeight))
            radius: Constants.radiusMd
            color: "transparent"

            Behavior on Layout.preferredHeight {
                enabled: root._heightAnimArmed && root.open
                NumberAnimation { duration: 155; easing.type: Easing.OutCubic }
            }

            ListView {
                id: popoverList
                anchors.fill: parent
                model: NotificationStore.history
                spacing: 6
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                displaced: Transition {
                    NumberAnimation { properties: "y"; duration: 145; easing.type: Easing.OutCubic }
                }

                delegate: NotificationCard {
                    variant: "history"
                    compact: true
                    cardWidth: popoverList.width
                    width: popoverList.width
                    uid: model.uid
                    appName: model.appName
                    summary: model.summary
                    body: model.body
                    iconSource: model.iconSource
                    imageSource: model.imageSource
                    urgency: model.urgency
                    timestampMs: model.timestampMs
                    nowMs: root.clockNowMs
                    hasActions: false
                    hasInlineReply: false
                    closing: model.closing
                    rev: model.rev

                    onDismissClicked: (id) => NotificationStore.removeNotification(id)
                }
            }
        }

        // Empty state well
        GlassCard {
            visible: NotificationStore.historyCount === 0
            variant: "well"
            wellFill: Theme.glassControlFill
            Layout.fillWidth: true
            padding: Constants.spaceMd

            Text {
                text: NotificationStore.serverEnabled
                    ? "No Notifications"
                    : "Notification server disabled."
                color: Theme.textOnSurfaceVariant
                font.family: Constants.fontSans
                font.pixelSize: Constants.fontSizeXs
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
        }

        // Open full history in Home
        GlassButton {
            visible: NotificationStore.historyCount > 0
            Layout.fillWidth: true
            icon: "open_in_new"
            label: NotificationStore.historyCount > 3
                ? ("View All (" + NotificationStore.historyCount + ") in Home")
                : "Open History in Home"
            implicitHeight: 32
            onClicked: {
                HostConfig.closePopovers();
                HostConfig.setHomeSection("notifications");
                HostConfig.setHomeVisible(true);
            }
        }
    }
}
