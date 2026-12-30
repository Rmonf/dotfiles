pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Networking
import "../config"

Singleton {
    id: root

    // The shell's own connection attempt failed because the password was wrong or missing
    signal authFailed(var network)

    property Network _attempt: null    // Network last connected from the shell, until it succeeds or fails

    // Only the views need the sorted list. It outlives them a little so it stays filled while they close.
    readonly property bool _listVisible: HostConfig.activePopover === "network"
        || (HostConfig.homeVisible && HostConfig.homeSection === "wifi")
    property bool _listLive: false
    on_ListVisibleChanged: {
        if (_listVisible) _listLive = true;
        else listReleaseTimer.restart();
    }

    readonly property var devices: Networking.devices ? Networking.devices.values : []

    readonly property var wifiDevice: {
        for (let i = 0; i < devices.length; i++) {
            const d = devices[i];
            if (d && d.type === DeviceType.Wifi) return d;
        }
        return null;
    }

    // The connected one if there are several (dock, USB adapter), otherwise the first
    readonly property var wiredDevice: {
        let first = null;
        for (let i = 0; i < devices.length; i++) {
            const d = devices[i];
            if (!d || d.type !== DeviceType.Wired) continue;
            if (d.connected) return d;
            if (!first) first = d;
        }
        return first;
    }

    readonly property bool hasWifiHardware: wifiDevice !== null
    readonly property bool wifiEnabled: Networking.wifiEnabled
    readonly property bool scanning: wifiDevice ? Boolean(wifiDevice.scannerEnabled) : false

    readonly property bool wiredConnected: wiredDevice ? Boolean(wiredDevice.connected) : false
    readonly property bool wifiConnected: wifiDevice ? Boolean(wifiDevice.connected) : false
    readonly property bool connected: wiredConnected || wifiConnected

    readonly property int wiredLinkSpeed: wiredDevice ? Number(wiredDevice.linkSpeed || 0) : 0

    readonly property var wifiNetworks: {
        if (!(_listVisible || _listLive) || !wifiDevice || !wifiDevice.networks) return [];
        const raw = wifiDevice.networks.values || [];
        const byName = {};
        for (let i = 0; i < raw.length; i++) {
            const net = raw[i];
            if (!net || !net.name || net.name.trim().length === 0) continue;
            const prev = byName[net.name];
            if (!prev
                || (net.connected && !prev.connected)
                || (!prev.connected && normalizeSignal(net.signalStrength) > normalizeSignal(prev.signalStrength))) {
                byName[net.name] = net;
            }
        }
        const list = Object.keys(byName).map(k => byName[k]);
        list.sort((a, b) => {
            if (a.connected !== b.connected) return a.connected ? -1 : 1;
            if (a.known !== b.known) return a.known ? -1 : 1;
            return normalizeSignal(b.signalStrength) - normalizeSignal(a.signalStrength);
        });
        return list;
    }

    readonly property var activeWifiNetwork: {
        const raw = (wifiDevice && wifiDevice.networks) ? (wifiDevice.networks.values || []) : [];
        for (let i = 0; i < raw.length; i++) {
            if (raw[i] && raw[i].connected && raw[i].name && raw[i].name.trim().length > 0) return raw[i];
        }
        return null;
    }

    readonly property string activeLabel: {
        if (wiredConnected) return wiredDevice.name || "Ethernet";
        if (activeWifiNetwork) return activeWifiNetwork.name;
        if (hasWifiHardware && !wifiEnabled) return "Wi-Fi Off";
        return "Offline";
    }

    readonly property real activeWifiSignal: activeWifiNetwork
        ? normalizeSignal(activeWifiNetwork.signalStrength)
        : 0.0

    readonly property string networkIcon: {
        if (wiredConnected) return "lan";
        if (wifiConnected) return signalIcon(activeWifiSignal);
        return "wifi_off";
    }

    function normalizeSignal(raw: real): real {
        if (isNaN(raw) || raw <= 0) return 0.0;
        return raw <= 1.0 ? raw : Math.min(1.0, raw / 100.0);
    }

    function signalIcon(strength: real): string {
        const s = normalizeSignal(strength);
        if (s >= 0.65) return "wifi";
        if (s >= 0.30) return "wifi_2_bar";
        return "wifi_1_bar";
    }

    function isSecured(net): bool {
        if (!net) return false;
        return net.security !== WifiSecurityType.Open && net.security !== WifiSecurityType.Owe;
    }

    function toggleWifi(): void {
        Networking.wifiEnabled = !Networking.wifiEnabled;
    }

    function setScanning(enabled: bool): void {
        if (wifiDevice) {
            wifiDevice.scannerEnabled = enabled;
        }
    }

    function connectNetwork(net, psk: string): void {
        if (!net) return;
        _attempt = net;
        if (psk && psk.length > 0 && net.connectWithPsk) {
            net.connectWithPsk(psk);
        } else {
            net.connect();
        }
    }

    function disconnectNetwork(net): void {
        if (net === _attempt) _attempt = null;
        if (net) net.disconnect();
    }

    function forgetNetwork(net): void {
        if (net === _attempt) _attempt = null;
        if (net) net.forget();
    }

    function _usesPassword(net): bool {
        return net.security === WifiSecurityType.WpaPsk
            || net.security === WifiSecurityType.Wpa2Psk
            || net.security === WifiSecurityType.Sae;
    }

    // NetworkManager reports a rejected password as NoSecrets: it asks for a new one and nobody answers
    Connections {
        target: root._attempt
        function onConnectedChanged() {
            if (root._attempt && root._attempt.connected) root._attempt = null;
        }
        function onConnectionFailed(reason) {
            const net = root._attempt;
            root._attempt = null;
            if (net && reason === ConnectionFailReason.NoSecrets && root._usesPassword(net)) root.authFailed(net);
        }
    }

    Timer {
        id: listReleaseTimer
        interval: 500
        onTriggered: root._listLive = root._listVisible
    }
}
