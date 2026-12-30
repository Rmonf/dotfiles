import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import "../../../config"
import "../../../components"
import "../../../services"

GlassPopover {
    id: root

    property var pendingNetwork: null
    property string pskInput: ""
    property string pskError: ""

    surfaceName: "popover-network"
    popoverWidth: 320

    // Also follows Wi-Fi being switched on or off while the popover is open
    readonly property bool scanWanted: open && NetworkService.hasWifiHardware && NetworkService.wifiEnabled
    onScanWantedChanged: NetworkService.setScanning(scanWanted)

    onOpenChanged: {
        if (!open) {
            pendingNetwork = null;
            pskInput = "";
        }
    }

    onPendingNetworkChanged: pskError = ""

    Connections {
        target: NetworkService
        function onAuthFailed(network) {
            // Never replace a password being typed for another network
            if (!root.open || (root.pendingNetwork && root.pendingNetwork !== network)) return;
            root.pendingNetwork = network;
            root.pskInput = "";
            root.pskError = "Password not accepted. Try again.";
            passwordField.forceActiveFocus();
        }
    }

    Component.onDestruction: {
        if (NetworkService.hasWifiHardware) {
            NetworkService.setScanning(false);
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
                icon: NetworkService.networkIcon
                size: 18
                filled: true
                color: Theme.primary
            }

            Text {
                text: "Network"
                color: Theme.textOnSurface
                font.family: Constants.fontSans
                font.pixelSize: Constants.fontSizeMd
                font.weight: Font.DemiBold
                Layout.fillWidth: true
            }

            GlassButton {
                visible: NetworkService.hasWifiHardware
                label: NetworkService.wifiEnabled ? "On" : "Off"
                active: NetworkService.wifiEnabled
                horizontalPadding: 10
                verticalPadding: 5
                implicitHeight: 32
                onClicked: NetworkService.toggleWifi()
            }
        }

        // Wired connection card (shown whenever an Ethernet device is present)
        Item {
            visible: NetworkService.wiredDevice !== null
            Layout.fillWidth: true
            implicitHeight: wiredRow.implicitHeight + Constants.spaceMd * 2

            Rectangle {
                anchors.fill: parent
                radius: 20
                color: Theme.glassControlFill
            }

            Rectangle {
                anchors.fill: parent
                radius: 20
                opacity: NetworkService.wiredConnected ? (Theme.isLight ? 0.18 : 0.18) : 0.0

                Behavior on opacity {
                    NumberAnimation { duration: Constants.animNormal; easing.type: Easing.OutCubic }
                }

                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: Theme.primary }
                    GradientStop { position: 1.0; color: Theme.secondary }
                }
            }

            RowLayout {
                id: wiredRow
                anchors.fill: parent
                anchors.margins: Constants.spaceMd
                spacing: Constants.spaceMd

                Icon {
                    icon: "lan"
                    size: 20
                    filled: NetworkService.wiredConnected
                    color: NetworkService.wiredConnected ? Theme.primary : Theme.textOnSurfaceVariant
                }

                ColumnLayout {
                    spacing: 2
                    Layout.fillWidth: true

                    Text {
                        text: NetworkService.wiredDevice ? (NetworkService.wiredDevice.name || "Ethernet") : "Ethernet"
                        textFormat: Text.PlainText
                        color: Theme.textOnSurface
                        font.family: Constants.fontSans
                        font.pixelSize: Constants.fontSizeSm
                        font.weight: Font.Medium
                    }

                    Text {
                        text: NetworkService.wiredConnected
                            ? (NetworkService.wiredLinkSpeed > 0
                                ? ("Connected · " + NetworkService.wiredLinkSpeed + " Mbps")
                                : "Connected")
                            : "Cable unplugged"
                        color: Theme.textOnSurfaceVariant
                        font.family: Constants.fontMono
                        font.pixelSize: Constants.fontSizeXs
                    }
                }
            }
        }

        // Inline PSK prompt for secured unknown Wi-Fi network
        GlassCard {
            visible: root.pendingNetwork !== null
            variant: "well"
            wellFill: Theme.glassControlFill
            Layout.fillWidth: true
            padding: Constants.spaceMd

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Constants.spaceSm

                Text {
                    text: root.pendingNetwork ? ("Password for " + root.pendingNetwork.name) : ""
                    textFormat: Text.PlainText
                    color: Theme.textOnSurface
                    font.family: Constants.fontSans
                    font.pixelSize: Constants.fontSizeXs
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }

                Text {
                    visible: root.pskError.length > 0
                    text: root.pskError
                    color: Theme.error
                    font.family: Constants.fontSans
                    font.pixelSize: Constants.fontSizeXs
                    Layout.fillWidth: true
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 34
                    radius: Constants.radiusSm
                    color: Theme.glassControlFill

                    TextInput {
                        id: passwordField
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        verticalAlignment: TextInput.AlignVCenter
                        echoMode: TextInput.Password
                        color: Theme.textOnSurface
                        font.family: Constants.fontSans
                        font.pixelSize: Constants.fontSizeSm
                        text: root.pskInput
                        onTextChanged: root.pskInput = text
                        onAccepted: {
                            if (root.pendingNetwork && root.pskInput.length > 0) {
                                NetworkService.connectNetwork(root.pendingNetwork, root.pskInput);
                                root.pendingNetwork = null;
                                root.pskInput = "";
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Constants.spaceSm

                    Item { Layout.fillWidth: true }

                    GlassButton {
                        label: "Cancel"
                        horizontalPadding: 10
                        verticalPadding: 5
                        implicitHeight: 30
                        onClicked: {
                            root.pendingNetwork = null;
                            root.pskInput = "";
                        }
                    }

                    GlassButton {
                        label: "Connect"
                        active: true
                        horizontalPadding: 12
                        verticalPadding: 5
                        implicitHeight: 30
                        onClicked: {
                            if (root.pendingNetwork && root.pskInput.length > 0) {
                                NetworkService.connectNetwork(root.pendingNetwork, root.pskInput);
                                root.pendingNetwork = null;
                                root.pskInput = "";
                            }
                        }
                    }
                }
            }
        }

        // Wi-Fi network list
        GlassCard {
            visible: NetworkService.hasWifiHardware && NetworkService.wifiEnabled
            variant: "well"
            wellFill: Theme.glassControlFill
            title: "Wi-Fi"
            titleIcon: "wifi"
            Layout.fillWidth: true
            padding: Constants.spaceMd

            Text {
                visible: NetworkService.wifiNetworks.length === 0
                text: "No networks found"
                color: Theme.textOnSurfaceVariant
                font.family: Constants.fontSans
                font.pixelSize: Constants.fontSizeXs
            }

            ClippingRectangle {
                visible: NetworkService.wifiNetworks.length > 0
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(220, wifiListCol.implicitHeight)
                radius: Constants.radiusSm
                color: "transparent"

                Flickable {
                    anchors.fill: parent
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    contentWidth: width
                    contentHeight: wifiListCol.implicitHeight

                ColumnLayout {
                    id: wifiListCol
                    width: parent.width
                    spacing: 4

                    Repeater {
                        model: ScriptModel { values: NetworkService.wifiNetworks }

                        delegate: Item {
                            id: netRow
                            required property var modelData
                            readonly property bool isConn: Boolean(modelData.connected)
                            readonly property bool isSecured: NetworkService.isSecured(modelData)
                            readonly property bool isHovered: netMouse.containsMouse

                            Layout.fillWidth: true
                            implicitHeight: 34

                            scale: netMouse.pressed ? 0.985 : 1.0
                            Behavior on scale {
                                NumberAnimation { duration: 90; easing.type: Easing.OutCubic }
                            }

                            Rectangle {
                                anchors.fill: parent
                                radius: Constants.radiusSm
                                opacity: netRow.isConn
                                    ? (netRow.isHovered ? (Theme.isLight ? 0.32 : 0.34) : (Theme.isLight ? 0.22 : 0.24))
                                    : (netRow.isHovered ? (Theme.isLight ? 0.16 : 0.18) : 0.0)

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
                                anchors.leftMargin: 10
                                anchors.rightMargin: 8
                                spacing: 8

                                Icon {
                                    icon: NetworkService.signalIcon(modelData.signalStrength)
                                    size: 16
                                    filled: netRow.isConn || netRow.isHovered
                                    color: (netRow.isConn || netRow.isHovered) ? Theme.primary : Theme.textOnSurfaceVariant
                                }

                                Text {
                                    text: modelData.name
                                    textFormat: Text.PlainText
                                    color: (netRow.isConn || netRow.isHovered) ? Theme.textOnSurface : Theme.textOnSurfaceVariant
                                    font.family: Constants.fontSans
                                    font.pixelSize: Constants.fontSizeSm - 1
                                    font.weight: netRow.isConn ? Font.DemiBold : Font.Normal
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }

                                Icon {
                                    visible: netRow.isSecured && !netRow.isConn
                                    icon: "lock"
                                    size: 13
                                    color: Theme.alpha(Theme.textOnSurfaceVariant, 0.7)
                                }

                                Text {
                                    visible: netRow.isConn || modelData.stateChanging
                                    text: modelData.stateChanging ? "…" : "Connected"
                                    color: Theme.primary
                                    font.family: Constants.fontSans
                                    font.pixelSize: Constants.fontSizeXs - 1
                                    font.weight: Font.Medium
                                }

                                // Forget button for known networks
                                Rectangle {
                                    visible: Boolean(modelData.known)
                                    width: 22
                                    height: 22
                                    radius: 6
                                    color: forgetMouse.containsMouse ? Theme.alpha(Theme.error, 0.22) : "transparent"

                                    Behavior on color {
                                        ColorAnimation { duration: Constants.animFast }
                                    }

                                    Icon {
                                        anchors.centerIn: parent
                                        icon: "delete"
                                        size: 14
                                        color: forgetMouse.containsMouse ? Theme.error : Theme.alpha(Theme.textOnSurfaceVariant, 0.6)
                                    }

                                    MouseArea {
                                        id: forgetMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: (mouse) => {
                                            mouse.accepted = true;
                                            NetworkService.forgetNetwork(modelData);
                                        }
                                    }
                                }
                            }

                            MouseArea {
                                id: netMouse
                                anchors.fill: parent
                                z: -1
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (netRow.isConn) {
                                        NetworkService.disconnectNetwork(modelData);
                                    } else if (modelData.known || !netRow.isSecured) {
                                        NetworkService.connectNetwork(modelData, "");
                                    } else {
                                        root.pendingNetwork = modelData;
                                        root.pskInput = "";
                                        passwordField.forceActiveFocus();
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
}
