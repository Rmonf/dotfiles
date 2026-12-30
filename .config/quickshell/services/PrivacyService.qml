pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

Singleton {
    id: root

    // Node `properties` and link `state` are only valid while the object is bound,
    // so every link has to be tracked here or its state never leaves Unlinked.
    PwObjectTracker {
        objects: root._nodes.concat(root._links)
    }

    readonly property var _nodes: Pipewire.nodes ? Array.from(Pipewire.nodes.values) : []
    readonly property var _links: Pipewire.links ? Array.from(Pipewire.links.values) : []

    // Ignore internal visualizer / effects capture streams
    function _isIgnoredCapture(node): bool {
        const props = node.properties || {};
        if (String(props["stream.capture.sink"] || "").toLowerCase() === "true") {
            return true;
        }
        const hay = (
            (node.name || "") + " " +
            (node.description || "") + " " +
            (node.nickname || "") + " " +
            String(props["application.name"] || "") + " " +
            String(props["media.name"] || "")
        ).toLowerCase();

        return hay.indexOf("cava") !== -1
            || hay.indexOf("noctalia") !== -1
            || hay.indexOf("spectrum") !== -1
            || hay.indexOf("easyeffects") !== -1
            || hay.indexOf("pavucontrol") !== -1;
    }

    function _mediaClass(node): string {
        return String((node.properties || {})["media.class"] || "").toLowerCase();
    }

    // Screencast streams published by a desktop portal (xdph names its nodes "xdph-streaming-*")
    function _isScreencast(node): bool {
        const props = node.properties || {};
        const hay = (
            (node.name || "") + " " +
            String(props["application.name"] || "") + " " +
            String(props["media.name"] || "")
        ).toLowerCase();

        return hay.indexOf("xdph") !== -1
            || hay.indexOf("xdg-desktop-portal") !== -1
            || hay.indexOf("xdpw") !== -1
            || hay.indexOf("screencast") !== -1
            || hay.indexOf("screen-cast") !== -1;
    }

    function _appNameFor(node): string {
        const props = node.properties || {};
        return String(props["application.name"] || node.nickname || node.description || node.name || "App");
    }

    // Classify each active link by what it captures (source) and who receives it (target)
    readonly property var _scanResult: {
        const links = _links;
        void _nodes;    // link.source / link.target do not notify when their node appears later

        const micApps = [];
        const camApps = [];
        const screenApps = [];

        for (let i = 0; i < links.length; i++) {
            const l = links[i];
            if (!l || l.state !== PwLinkState.Active) continue;

            const source = l.source;
            const target = l.target;
            if (!source || !target || !source.ready || !target.ready) continue;

            const targetClass = _mediaClass(target);
            let apps = null;

            if (_isScreencast(source)) {
                apps = screenApps;
            } else if (targetClass === "stream/input/video") {
                apps = camApps;
            } else if (targetClass === "stream/input/audio") {
                // Recording an output device or another app's playback is not a microphone
                const sourceClass = _mediaClass(source);
                const isPlayback = sourceClass.startsWith("audio/sink")
                    || sourceClass.startsWith("stream/output/");
                if (!isPlayback && !_isIgnoredCapture(target)) apps = micApps;
            }
            if (!apps) continue;

            const appName = _appNameFor(target);
            if (apps.indexOf(appName) === -1) apps.push(appName);
        }

        return {
            micApps: micApps,
            camApps: camApps,
            screenApps: screenApps
        };
    }

    readonly property var micApps: (_scanResult && _scanResult.micApps) ? _scanResult.micApps : []
    readonly property var camApps: (_scanResult && _scanResult.camApps) ? _scanResult.camApps : []
    readonly property var screenApps: (_scanResult && _scanResult.screenApps) ? _scanResult.screenApps : []

    readonly property bool micActive: micApps.length > 0
    readonly property bool cameraActive: camApps.length > 0
    readonly property bool screenShareActive: screenApps.length > 0
    readonly property bool anyActive: micActive || cameraActive || screenShareActive
}
