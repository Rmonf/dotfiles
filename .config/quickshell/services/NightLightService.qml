pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../config"

Singleton {
    id: root

    readonly property int minTemp: 3000
    readonly property int maxTemp: 6500

    property bool available: false
    property bool enabled: false
    property bool _userToggled: false
    readonly property int temperature: HostConfig.nightLightTemp

    // One-shot startup probe: checks hyprsunset availability and syncs live state if already running
    Process {
        id: checkProc
        command: [
            "sh", "-c",
            "if command -v hyprsunset >/dev/null 2>&1; then "
            + "echo 'AVAIL|1'; "
            + "if pgrep -x hyprsunset >/dev/null 2>&1; then "
            + "id=$(hyprctl hyprsunset identity get 2>/dev/null | tr -d '[:space:]'); "
            + "if [ \"$id\" = \"false\" ]; then "
            + "temp=$(hyprctl hyprsunset temperature 2>/dev/null | tr -d '[:space:]'); "
            + "printf 'STATE|1|%s\\n' \"$temp\"; "
            + "else echo 'STATE|0|'; fi; "
            + "else echo 'STATE|0|'; fi; "
            + "else echo 'AVAIL|0'; fi"
        ]
        running: true
        stdout: SplitParser {
            onRead: (line) => {
                const parts = line.trim().split("|");
                if (parts[0] === "AVAIL") {
                    root.available = (parts[1] === "1");
                } else if (parts[0] === "STATE" && !root._userToggled) {
                    const isOn = (parts[1] === "1");
                    root.enabled = isOn;
                    if (isOn && parts.length >= 3 && parts[2].length > 0) {
                        const t = parseInt(parts[2], 10);
                        if (!isNaN(t) && t >= root.minTemp && t <= root.maxTemp) {
                            const stepped = Math.round(t / 50) * 50;
                            HostConfig.nightLightTemp = Math.max(root.minTemp, Math.min(root.maxTemp, stepped));
                        }
                    }
                }
            }
        }
    }

    Process {
        id: applyProc
    }

    // Debounce slider drags so hyprctl hyprsunset sends smooth updates
    Timer {
        id: tempDebounce
        interval: 60
        repeat: false
        onTriggered: root._syncHyprsunset()
    }

    function _syncHyprsunset(): void {
        if (!available) return;
        if (applyProc.running) applyProc.running = false;

        if (enabled) {
            const temp = Math.max(minTemp, Math.min(maxTemp, Math.round(HostConfig.nightLightTemp)));
            // Use hyprctl IPC if daemon is already running; otherwise start hyprsunset detached
            applyProc.command = [
                "sh", "-c",
                "if pgrep -x hyprsunset >/dev/null 2>&1; then "
                + "hyprctl hyprsunset temperature \"$1\" >/dev/null 2>&1; "
                + "else "
                + "setsid hyprsunset -t \"$1\" >/dev/null 2>&1 </dev/null & "
                + "fi",
                "--", String(temp)
            ];
        } else {
            applyProc.command = [
                "sh", "-c",
                "if pgrep -x hyprsunset >/dev/null 2>&1; then "
                + "hyprctl hyprsunset identity >/dev/null 2>&1; "
                + "fi"
            ];
        }
        applyProc.running = true;
    }

    function setEnabled(on: bool): bool {
        _userToggled = true;
        if (!available) {
            enabled = false;
            return false;
        }
        enabled = Boolean(on);
        tempDebounce.stop();
        _syncHyprsunset();
        return enabled;
    }

    function toggle(): bool {
        return setEnabled(!enabled);
    }

    function setTemperature(kelvin: int): int {
        const stepped = Math.round(Number(kelvin) / 50) * 50;
        const clamped = Math.max(minTemp, Math.min(maxTemp, stepped));
        if (!isNaN(clamped)) {
            HostConfig.nightLightTemp = clamped;
            if (enabled) {
                tempDebounce.restart();
            }
        }
        return HostConfig.nightLightTemp;
    }
}
