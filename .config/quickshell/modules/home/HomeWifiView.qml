import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import "../../config"
import "../../components"
import "../../services"

ColumnLayout {
    id: root

    property bool active: false
    property var pendingNetwork: null
    property string pskInput: ""
    property string pskError: ""

    signal restoreFocusRequested()

    spacing: Constants.spaceMd

    Timer {
        id: scanStartTimer
        interval: 350
        repeat: false
        onTriggered: {
            if (root.active && NetworkService.hasWifiHardware && NetworkService.wifiEnabled) {
                NetworkService.setScanning(true);
            }
        }
    }

    function _syncScanning(): void {
        if (!NetworkService.hasWifiHardware) return;
        if (active && NetworkService.wifiEnabled) {
            scanStartTimer.restart();
        } else {
            scanStartTimer.stop();
            if (NetworkService.scanning) {
                NetworkService.setScanning(false);
            }
        }
    }

    Component.onCompleted: _syncScanning()
    onPendingNetworkChanged: pskError = ""

    Connections {
        target: NetworkService
        function onWifiEnabledChanged() { root._syncScanning(); }
        function onHasWifiHardwareChanged() { root._syncScanning(); }
        function onAuthFailed(network) {
            // Never replace a password being typed for another network
            if (!root.active || (root.pendingNetwork && root.pendingNetwork !== network)) return;
            root.pendingNetwork = network;
            root.pskInput = "";
            root.pskError = "Password not accepted. Try again.";
            passwordField.forceActiveFocus();
        }
    }

    onActiveChanged: {
        _syncScanning();
        if (!active) {
            pendingNetwork = null;
            pskInput = "";
        }
    }

    Component.onDestruction: {
        scanStartTimer.stop();
        if (NetworkService.hasWifiHardware && NetworkService.scanning) {
            NetworkService.setScanning(false);
        }
    }

    // Top summary & controls row
    RowLayout {
        Layout.fillWidth: true
        spacing: Constants.spaceMd

        // Wired Ethernet card (when present)
        GlassCard {
            visible: NetworkService.wiredDevice !== null
            variant: "well"
            Layout.fillWidth: true
            padding: Constants.spaceMd

            RowLayout {
                Layout.fillWidth: true
                spacing: Constants.spaceMd

                Rectangle {
                    width: 38
                    height: 38
                    radius: 19
                    color: NetworkService.wiredConnected
                        ? Theme.alpha(Theme.primary, Theme.isLight ? 0.22 : 0.26)
                        : Theme.glassControlFill

                    Icon {
                        anchors.centerIn: parent
                        icon: "lan"
                        size: 20
                        filled: NetworkService.wiredConnected
                        color: NetworkService.wiredConnected ? Theme.primary : Theme.textOnSurfaceVariant
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        text: NetworkService.wiredDevice ? (NetworkService.wiredDevice.name || "Ethernet") : "Ethernet"
                        textFormat: Text.PlainText
                        color: Theme.textOnSurface
                        font.family: Constants.fontSans
                        font.pixelSize: Constants.fontSizeSm
                        font.weight: Font.DemiBold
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

        // Wi-Fi Adapter control card
        GlassCard {
            variant: "well"
            Layout.fillWidth: true
            padding: Constants.spaceMd

            RowLayout {
                Layout.fillWidth: true
                spacing: Constants.spaceMd

                Rectangle {
                    width: 38
                    height: 38
                    radius: 19
                    color: NetworkService.wifiConnected
                        ? Theme.alpha(Theme.primary, Theme.isLight ? 0.22 : 0.26)
                        : Theme.glassControlFill

                    Icon {
                        anchors.centerIn: parent
                        icon: NetworkService.hasWifiHardware
                            ? (NetworkService.wifiEnabled ? NetworkService.signalIcon(NetworkService.activeWifiSignal) : "wifi_off")
                            : "wifi_off"
                        size: 20
                        filled: NetworkService.wifiConnected
                        color: NetworkService.wifiConnected ? Theme.primary : Theme.textOnSurfaceVariant
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        text: "Wi-Fi"
                        color: Theme.textOnSurface
                        font.family: Constants.fontSans
                        font.pixelSize: Constants.fontSizeSm
                        font.weight: Font.DemiBold
                    }

                    Text {
                        text: !NetworkService.hasWifiHardware
                            ? "No Wi-Fi adapter detected"
                            : (NetworkService.activeWifiNetwork
                                ? NetworkService.activeWifiNetwork.name
                                : (NetworkService.wifiEnabled ? "Not connected" : "Disabled"))
                        textFormat: Text.PlainText
                        color: Theme.textOnSurfaceVariant
                        font.family: Constants.fontSans
                        font.pixelSize: Constants.fontSizeXs
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                GlassButton {
                    visible: NetworkService.hasWifiHardware
                    label: NetworkService.wifiEnabled ? "On" : "Off"
                    active: NetworkService.wifiEnabled
                    horizontalPadding: 12
                    verticalPadding: 6
                    implicitHeight: 34
                    onClicked: NetworkService.toggleWifi()
                }
            }
        }
    }

    // Inline PSK prompt for unknown secured Wi-Fi network
    GlassCard {
        visible: root.pendingNetwork !== null
        variant: "well"
        Layout.fillWidth: true
        padding: Constants.spaceMd

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Constants.spaceSm

            Text {
                text: root.pendingNetwork ? ("Enter password for \"" + root.pendingNetwork.name + "\"") : ""
                textFormat: Text.PlainText
                color: Theme.textOnSurface
                font.family: Constants.fontSans
                font.pixelSize: Constants.fontSizeSm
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

            RowLayout {
                Layout.fillWidth: true
                spacing: Constants.spaceSm

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 36
                    radius: Constants.radiusSm
                    color: Theme.glassControlFill

                    TextInput {
                        id: passwordField
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        verticalAlignment: TextInput.AlignVCenter
                        echoMode: TextInput.Password
                        color: Theme.textOnSurface
                        font.family: Constants.fontSans
                        font.pixelSize: Constants.fontSizeSm
                        text: root.pskInput
                        onTextChanged: root.pskInput = text
                        Keys.onUpPressed: (event) => { event.accepted = true; }
                        Keys.onDownPressed: (event) => { event.accepted = true; }
                        Keys.onEscapePressed: (event) => {
                            root.pendingNetwork = null;
                            root.pskInput = "";
                            root.restoreFocusRequested();
                            event.accepted = true;
                        }
                        onAccepted: {
                            if (root.pendingNetwork && root.pskInput.length > 0) {
                                NetworkService.connectNetwork(root.pendingNetwork, root.pskInput);
                                root.pendingNetwork = null;
                                root.pskInput = "";
                                root.restoreFocusRequested();
                            }
                        }
                    }
                }

                GlassButton {
                    label: "Cancel"
                    implicitHeight: 36
                    onClicked: {
                        root.pendingNetwork = null;
                        root.pskInput = "";
                        root.restoreFocusRequested();
                    }
                }

                GlassButton {
                    label: "Connect"
                    active: true
                    implicitHeight: 36
                    onClicked: {
                        if (root.pendingNetwork && root.pskInput.length > 0) {
                            NetworkService.connectNetwork(root.pendingNetwork, root.pskInput);
                            root.pendingNetwork = null;
                            root.pskInput = "";
                            root.restoreFocusRequested();
                        }
                    }
                }
            }
        }
    }

    // Available Wi-Fi Networks list
    GlassCard {
        variant: "well"
        title: NetworkService.scanning ? "Available Networks · Scanning…" : "Available Networks"
        titleIcon: "wifi"
        Layout.fillWidth: true
        Layout.fillHeight: true
        padding: Constants.spaceMd

        Text {
            visible: !NetworkService.hasWifiHardware || !NetworkService.wifiEnabled || NetworkService.wifiNetworks.length === 0
            text: !NetworkService.hasWifiHardware
                ? "This host is connected via Ethernet with no Wi-Fi radio available."
                : (!NetworkService.wifiEnabled
                    ? "Turn Wi-Fi on to scan for nearby networks."
                    : "No Wi-Fi networks found yet.")
            color: Theme.textOnSurfaceVariant
            font.family: Constants.fontSans
            font.pixelSize: Constants.fontSizeSm
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }

        ClippingRectangle {
            visible: NetworkService.hasWifiHardware && NetworkService.wifiEnabled && NetworkService.wifiNetworks.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: Constants.radiusSm
            color: "transparent"

            ListView {
                id: wifiList
                anchors.fill: parent
                spacing: 6
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                keyNavigationEnabled: false
                cacheBuffer: 80
                model: ScriptModel { values: NetworkService.wifiNetworks }

                delegate: Item {
                    id: netRow
                    required property var modelData
                    readonly property bool isConn: Boolean(modelData.connected)
                    readonly property bool isSecured: NetworkService.isSecured(modelData)
                    readonly property bool isHovered: netMouse.containsMouse

                    width: ListView.view ? ListView.view.width : 0
                    height: 40

                        scale: netMouse.pressed ? 0.99 : 1.0
                        Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

                        Rectangle {
                            anchors.fill: parent
                            radius: Constants.radiusSm
                            color: Theme.glassControlFill
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: Constants.radiusSm
                            opacity: netRow.isConn
                                ? (netRow.isHovered ? (Theme.isLight ? 0.34 : 0.36) : (Theme.isLight ? 0.24 : 0.26))
                                : (netRow.isHovered ? (Theme.isLight ? 0.16 : 0.18) : 0.0)
                            visible: opacity > 0.005

                            Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0.0; color: Theme.primary }
                                GradientStop { position: 1.0; color: Theme.tertiary }
                            }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 10
                            spacing: 10

                            Icon {
                                icon: NetworkService.signalIcon(modelData.signalStrength)
                                size: 18
                                filled: netRow.isConn || netRow.isHovered
                                color: (netRow.isConn || netRow.isHovered) ? Theme.primary : Theme.textOnSurfaceVariant
                            }

                            Text {
                                text: modelData.name
                                textFormat: Text.PlainText
                                color: Theme.textOnSurface
                                font.family: Constants.fontSans
                                font.pixelSize: Constants.fontSizeSm
                                font.weight: netRow.isConn ? Font.DemiBold : Font.Medium
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            Text {
                                text: Math.round(NetworkService.normalizeSignal(modelData.signalStrength) * 100) + "%"
                                color: Theme.alpha(Theme.textOnSurfaceVariant, 0.78)
                                font.family: Constants.fontMono
                                font.pixelSize: Constants.fontSizeXs - 1
                                font.features: ({ "tnum": 1 })
                            }

                            Icon {
                                visible: netRow.isSecured && !netRow.isConn
                                icon: "lock"
                                size: 14
                                color: Theme.alpha(Theme.textOnSurfaceVariant, 0.72)
                            }

                            Text {
                                visible: netRow.isConn || modelData.stateChanging
                                text: modelData.stateChanging ? "Connecting…" : "Connected"
                                color: Theme.primary
                                font.family: Constants.fontSans
                                font.pixelSize: Constants.fontSizeXs
                                font.weight: Font.DemiBold
                            }

                            // Forget button for known networks
                            Rectangle {
                                visible: Boolean(modelData.known)
                                width: 26
                                height: 26
                                radius: 7
                                color: forgetMouse.containsMouse ? Theme.alpha(Theme.error, 0.22) : "transparent"

                                Behavior on color { ColorAnimation { duration: Constants.animFast } }

                                Icon {
                                    anchors.centerIn: parent
                                    icon: "delete"
                                    size: 15
                                    color: forgetMouse.containsMouse ? Theme.error : Theme.alpha(Theme.textOnSurfaceVariant, 0.65)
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
