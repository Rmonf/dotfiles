pragma Singleton

import QtQuick
import Quickshell
import "../config"

Singleton {
    id: root

    // Only touch UPower D-Bus when a battery actually exists in /sys/class/power_supply/BAT*
    Loader {
        id: upowerLoader
        active: HostConfig.detectedBattery
        source: "UPowerBridge.qml"
    }

    readonly property var _bat: upowerLoader.item
    readonly property bool hasRealBattery: _bat !== null && Boolean(_bat.ready)
    readonly property bool isMockBattery: !hasRealBattery && HostConfig.laptopPreviewMode

    readonly property int percentage: {
        if (hasRealBattery) {
            const raw = _bat.percentage;
            if (isNaN(raw)) return 0;
            return Math.round(raw <= 1.0 ? raw * 100 : raw);
        }
        return isMockBattery ? 78 : 100;
    }

    readonly property bool charging: hasRealBattery ? Boolean(_bat.charging) : false
    readonly property bool fullyCharged: hasRealBattery ? Boolean(_bat.fullyCharged) : false

    readonly property string statusText: {
        if (isMockBattery) return "Preview · 4h 12m remaining";
        if (!hasRealBattery) return "AC Power";
        if (fullyCharged) return "Fully Charged";
        if (charging) {
            const t = formatDuration(_bat.timeToFull);
            return t.length > 0 ? ("Charging · " + t + " to full") : "Charging";
        }
        const rem = formatDuration(_bat.timeToEmpty);
        return rem.length > 0 ? ("On Battery · " + rem + " left") : "Discharging";
    }

    readonly property real watts: hasRealBattery ? _bat.changeRate : (isMockBattery ? 9.4 : 0)

    readonly property string batteryIcon: {
        if (charging) {
            if (percentage >= 90) return "battery_charging_full";
            if (percentage >= 60) return "battery_charging_80";
            if (percentage >= 30) return "battery_charging_50";
            return "battery_charging_20";
        }
        if (percentage >= 95) return "battery_full";
        if (percentage >= 80) return "battery_6_bar";
        if (percentage >= 65) return "battery_5_bar";
        if (percentage >= 50) return "battery_4_bar";
        if (percentage >= 35) return "battery_3_bar";
        if (percentage >= 20) return "battery_2_bar";
        if (percentage >= 10) return "battery_1_bar";
        return "battery_alert";
    }

    readonly property bool isLow: !charging && percentage <= 20

    function formatDuration(secs: real): string {
        if (!secs || secs <= 0 || isNaN(secs)) return "";
        const totalMins = Math.round(secs / 60);
        const h = Math.floor(totalMins / 60);
        const m = totalMins % 60;
        if (h > 0) return h + "h " + m + "m";
        return m + "m";
    }

    // Detached, so that a running hyprlock never holds back the next action
    function _run(cmd: string): void {
        Quickshell.execDetached(["sh", "-c", cmd]);
    }

    function lock(): void {
        _run("if pgrep -x hypridle >/dev/null 2>&1; then loginctl lock-session; else pidof hyprlock >/dev/null 2>&1 || hyprlock; fi");
    }

    function suspend(): void {
        _run("systemctl suspend");
    }

    function logout(): void {
        _run("command -v hyprshutdown >/dev/null 2>&1 && hyprshutdown || hyprctl dispatch 'hl.dsp.exit()'");
    }

    function reboot(): void {
        _run("systemctl reboot");
    }

    function poweroff(): void {
        _run("systemctl poweroff");
    }
}
