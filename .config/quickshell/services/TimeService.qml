pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    readonly property date now: clock.date
    readonly property string dateShort: Qt.formatDateTime(clock.date, "dd/MM")
    readonly property string timeShort: Qt.formatDateTime(clock.date, "HH:mm")
    readonly property string fullDate: Qt.formatDateTime(clock.date, "dddd, d MMM")
}
