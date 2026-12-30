pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

Singleton {
    id: root

    // Keep all PipeWire nodes tracked so .audio and .properties stay live
    PwObjectTracker {
        objects: (Pipewire.nodes && Pipewire.nodes.values) ? Pipewire.nodes.values : []
    }

    readonly property var defaultSink: Pipewire.defaultAudioSink
    readonly property var defaultSource: Pipewire.defaultAudioSource

    readonly property bool ready: Pipewire.ready && defaultSink !== null && defaultSink.audio !== null

    readonly property real volume: (defaultSink && defaultSink.audio && !isNaN(defaultSink.audio.volume))
        ? Math.max(0, Math.min(1.5, defaultSink.audio.volume))
        : 0.0
    readonly property int volumePercent: Math.round(volume * 100)
    readonly property bool muted: defaultSink && defaultSink.audio ? Boolean(defaultSink.audio.muted) : false

    readonly property real micVolume: (defaultSource && defaultSource.audio && !isNaN(defaultSource.audio.volume))
        ? Math.max(0, Math.min(1.5, defaultSource.audio.volume))
        : 0.0
    readonly property int micPercent: Math.round(micVolume * 100)
    readonly property bool micMuted: defaultSource && defaultSource.audio ? Boolean(defaultSource.audio.muted) : false

    readonly property string sinkName: {
        if (!defaultSink) return "No output";
        return defaultSink.nickname || defaultSink.description || defaultSink.name || "Output";
    }

    readonly property string sourceName: {
        if (!defaultSource) return "No input";
        return defaultSource.nickname || defaultSource.description || defaultSource.name || "Input";
    }

    readonly property var sinks: {
        const nodes = Pipewire.nodes ? Pipewire.nodes.values : [];
        const out = [];
        for (let i = 0; i < nodes.length; i++) {
            const n = nodes[i];
            if (n && n.isSink && !n.isStream && n.audio !== null) {
                out.push(n);
            }
        }
        return out;
    }

    readonly property var sources: {
        const nodes = Pipewire.nodes ? Pipewire.nodes.values : [];
        const out = [];
        for (let i = 0; i < nodes.length; i++) {
            const n = nodes[i];
            if (n && !n.isSink && !n.isStream && n.audio !== null) {
                const nm = (n.name || "").toLowerCase();
                if (nm.indexOf(".monitor") === -1) {
                    out.push(n);
                }
            }
        }
        return out;
    }

    readonly property string volumeIcon: {
        if (muted || volumePercent === 0) return "volume_off";
        if (volumePercent < 35) return "volume_down";
        return "volume_up";
    }

    readonly property string micIcon: micMuted ? "mic_off" : "mic"

    function setVolume(v: real): void {
        if (!defaultSink || !defaultSink.audio) return;
        const clamped = Math.max(0.0, Math.min(1.0, v));
        defaultSink.audio.volume = clamped;
        if (clamped > 0 && defaultSink.audio.muted) {
            defaultSink.audio.muted = false;
        }
    }

    function stepVolume(delta: real): void {
        setVolume(volume + delta);
    }

    function toggleMute(): void {
        if (!defaultSink || !defaultSink.audio) return;
        defaultSink.audio.muted = !defaultSink.audio.muted;
    }

    function setMicVolume(v: real): void {
        if (!defaultSource || !defaultSource.audio) return;
        const clamped = Math.max(0.0, Math.min(1.0, v));
        defaultSource.audio.volume = clamped;
        if (clamped > 0 && defaultSource.audio.muted) {
            defaultSource.audio.muted = false;
        }
    }

    function toggleMicMute(): void {
        if (!defaultSource || !defaultSource.audio) return;
        defaultSource.audio.muted = !defaultSource.audio.muted;
    }

    function setDefaultSink(node): void {
        if (node) {
            Pipewire.preferredDefaultAudioSink = node;
        }
    }

    function setDefaultSource(node): void {
        if (node) {
            Pipewire.preferredDefaultAudioSource = node;
        }
    }

    function nodeLabel(node): string {
        if (!node) return "";
        return node.nickname || node.description || node.name || "Device";
    }
}
