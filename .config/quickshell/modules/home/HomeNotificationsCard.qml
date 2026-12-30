import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import "../../config"
import "../../components"
import "../../services"
import "../notifications"

ColumnLayout {
    id: root

    property real clockNowMs: Date.now()

    spacing: Constants.spaceMd

    function _markSeen(): void {
        clockNowMs = Date.now();
        if (NotificationStore.unreadCount > 0) {
            NotificationStore.clearUnread();
        }
        NotificationStore.dismissAllToasts();
    }

    Component.onCompleted: {
        if (visible) _markSeen();
    }
    onVisibleChanged: {
        if (visible) _markSeen();
    }

    // Lightweight relative-time refresher strictly gated to visible UI with history
    Timer {
        interval: 30000
        repeat: true
        running: root.visible && NotificationStore.historyCount > 0
        onTriggered: root.clockNowMs = Date.now()
    }

    // Do Not Disturb toggle card
    GlassCard {
        variant: "well"
        Layout.fillWidth: true
        padding: Constants.spaceMd

        RowLayout {
            Layout.fillWidth: true
            spacing: Constants.spaceMd

            Rectangle {
                implicitWidth: 38
                implicitHeight: 38
                radius: 19
                color: NotificationStore.dnd
                    ? Theme.alpha(Theme.primary, Theme.isLight ? 0.22 : 0.28)
                    : Theme.glassControlFill

                Icon {
                    anchors.centerIn: parent
                    icon: NotificationStore.dnd ? "do_not_disturb_on" : "notifications"
                    size: 20
                    filled: NotificationStore.dnd
                    color: NotificationStore.dnd ? Theme.primary : Theme.textOnSurfaceVariant
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 2

                Text {
                    text: "Do Not Disturb"
                    color: Theme.textOnSurface
                    font.family: Constants.fontSans
                    font.pixelSize: Constants.fontSizeSm
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }

                Text {
                    text: NotificationStore.dnd
                        ? "Only critical alerts pop up"
                        : "Allow incoming notifications"
                    color: Theme.textOnSurfaceVariant
                    font.family: Constants.fontSans
                    font.pixelSize: Constants.fontSizeXs
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }

            GlassButton {
                label: NotificationStore.dnd ? "On" : "Off"
                active: NotificationStore.dnd
                horizontalPadding: 14
                verticalPadding: 6
                implicitHeight: 34
                onClicked: NotificationStore.toggleDnd()
            }
        }
    }

    // Live Notification History container
    GlassCard {
        variant: "well"
        Layout.fillWidth: true
        Layout.fillHeight: true
        padding: Constants.spaceMd

        // Header row: History title + count pill + Clear All
        RowLayout {
            Layout.fillWidth: true
            spacing: Constants.spaceSm

            Icon {
                icon: "history"
                size: 17
                filled: true
                color: Theme.primary
            }

            Text {
                text: "History"
                color: Theme.textOnSurface
                font.family: Constants.fontSans
                font.pixelSize: Constants.fontSizeSm
                font.weight: Font.DemiBold
                font.letterSpacing: 0.25
            }

            Rectangle {
                visible: NotificationStore.historyCount > 0
                implicitWidth: Math.max(22, countLabel.implicitWidth + 10)
                implicitHeight: 19
                radius: 9.5
                color: Theme.alpha(Theme.primary, Theme.isLight ? 0.16 : 0.22)

                Text {
                    id: countLabel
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

            GlassButton {
                visible: NotificationStore.historyCount > 0
                icon: "delete_sweep"
                label: "Clear All"
                horizontalPadding: 10
                verticalPadding: 4
                implicitHeight: 28
                onClicked: NotificationStore.clearHistory()
            }
        }

        // Virtualized History List
        ClippingRectangle {
            visible: NotificationStore.historyCount > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 16
            color: "transparent"

            ListView {
                id: historyList
                anchors.fill: parent
                model: NotificationStore.history
                spacing: 8
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                reuseItems: false
                keyNavigationEnabled: false
                // Up/Down must not switch section while a reply is being typed
                Keys.onUpPressed: (event) => { event.accepted = Window.activeFocusItem !== historyList; }
                Keys.onDownPressed: (event) => { event.accepted = Window.activeFocusItem !== historyList; }

                displaced: Transition {
                    NumberAnimation { properties: "y"; duration: 145; easing.type: Easing.OutCubic }
                }

                delegate: NotificationCard {
                    variant: "history"
                    cardWidth: historyList.width
                    width: historyList.width
                    uid: model.uid
                    appName: model.appName
                    summary: model.summary
                    body: model.body
                    iconSource: model.iconSource
                    imageSource: model.imageSource
                    urgency: model.urgency
                    timestampMs: model.timestampMs
                    nowMs: root.clockNowMs
                    hasActions: model.hasActions
                    hasInlineReply: model.hasInlineReply
                    inlineReplyPlaceholder: model.inlineReplyPlaceholder
                    closing: model.closing
                    rev: model.rev

                    onDismissClicked: (id) => NotificationStore.removeNotification(id)
                    onActionClicked: (id, actionId) => NotificationStore.invokeAction(id, actionId)
                    onReplySubmitted: (id, text) => NotificationStore.sendInlineReply(id, text)
                }
            }
        }

        // Empty state
        Item {
            visible: NotificationStore.historyCount === 0
            Layout.fillWidth: true
            Layout.fillHeight: true

            Column {
                anchors.centerIn: parent
                width: Math.min(parent.width, 380)
                spacing: Constants.spaceSm

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 56
                    height: 56
                    radius: 28
                    color: Theme.glassControlFill

                    Icon {
                        anchors.centerIn: parent
                        icon: NotificationStore.serverEnabled ? "notifications_none" : "hourglass_top"
                        size: 26
                        color: Theme.textOnSurfaceVariant
                    }
                }

                Text {
                    width: parent.width
                    text: NotificationStore.serverEnabled
                        ? "No Notifications"
                        : "Notification Server Disabled"
                    color: Theme.textOnSurface
                    font.family: Constants.fontSans
                    font.pixelSize: Constants.fontSizeMd
                    font.weight: Font.DemiBold
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                }

                Text {
                    visible: !NotificationStore.serverEnabled
                    width: parent.width
                    text: "Enable enableNotificationServer in host.json to receive desktop notifications."
                    color: Theme.textOnSurfaceVariant
                    font.family: Constants.fontSans
                    font.pixelSize: Constants.fontSizeXs
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                }
            }
        }
    }
}
