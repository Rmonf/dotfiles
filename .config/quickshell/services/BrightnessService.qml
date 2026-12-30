pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../config"

Singleton {
    id: root

    property real level: 0.75

    readonly property int percent: Math.round(level * 100)
    readonly property bool isMock: !HostConfig.detectedBacklight && HostConfig.laptopPreviewMode

    readonly property string brightnessIcon: {
        if (percent >= 70) return "brightness_high";
        if (percent >= 35) return "brightness_medium";
        return "brightness_low";
    }

    // Percent of the latest setLevel() request and of the write currently running (-1 = none)
    property int _wantedPct: -1
    property int _sentPct: -1
    property bool _discardRead: false

    // Every brightnessctl call must use the same -e4 curve, or percentages stop matching.
    // With -m, both reads and writes print "device,class,raw,percent%,max".
    function _applyOutput(line: string): void {
        const v = parseInt(line.trim().split(",")[3], 10);
        if (!isNaN(v)) {
            level = Math.max(0.01, Math.min(1.0, v / 100.0));
        }
    }

    Process {
        id: readProc
        command: ["sh", "-c", "command -v brightnessctl >/dev/null 2>&1 && exec brightnessctl -m -e4"]
        stdout: SplitParser {
            onRead: (line) => {
                // A read that overlaps a write may report the old value
                if (!root._discardRead) root._applyOutput(line);
            }
        }
    }

    Process {
        id: writeProc
        stdout: SplitParser {
            // Show the value the hardware really accepted, unless a newer request is waiting
            onRead: (line) => {
                if (root._wantedPct === root._sentPct) root._applyOutput(line);
            }
        }
        onExited: {
            if (root._wantedPct !== root._sentPct) root._startWrite();
        }
    }

    // One write at a time; requests made meanwhile collapse into the latest value
    function _startWrite(): void {
        _sentPct = _wantedPct;
        writeProc.command = ["sh", "-c", "command -v brightnessctl >/dev/null 2>&1 && exec brightnessctl -m -e4 -n2 set " + _sentPct + "%"];
        writeProc.running = true;
    }

    Timer {
        interval: 4000
        repeat: true
        running: HostConfig.detectedBacklight
        triggeredOnStart: true
        onTriggered: {
            if (readProc.running || writeProc.running) return;
            root._discardRead = false;
            readProc.running = true;
        }
    }

    function setLevel(v: real): void {
        const clamped = Math.max(0.05, Math.min(1.0, v));
        level = clamped;
        if (HostConfig.detectedBacklight) {
            _discardRead = true;
            _wantedPct = Math.round(clamped * 100);
            if (!writeProc.running) _startWrite();
        }
    }

    function step(delta: real): void {
        setLevel(level + delta);
    }
}
