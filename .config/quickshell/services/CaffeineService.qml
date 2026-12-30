pragma Singleton

import QtQuick
import Quickshell

// State holder for Wayland idle inhibition (Caffeine).
// The persistent Wayland IdleInhibitor surface lives in shell.qml so closing
// the lazy-loaded HomePanel (or hiding the Bar) never drops active inhibition.
Singleton {
    id: root

    property bool active: false

    readonly property string icon: active ? "coffee" : "coffee_maker"
    readonly property string statusText: active ? "On" : "Off"

    function toggle(): bool {
        active = !active;
        return active;
    }
}
