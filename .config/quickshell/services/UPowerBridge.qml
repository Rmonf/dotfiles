import QtQuick
import Quickshell.Services.UPower

QtObject {
    id: bridge

    readonly property var dev: UPower.displayDevice
    readonly property bool ready: dev !== null && dev.ready && dev.isPresent && dev.isLaptopBattery
    readonly property real percentage: ready && !isNaN(dev.percentage) ? dev.percentage : 0
    readonly property bool charging: ready && (dev.state === UPowerDeviceState.Charging || dev.state === UPowerDeviceState.PendingCharge)
    readonly property bool fullyCharged: ready && dev.state === UPowerDeviceState.FullyCharged
    readonly property real timeToEmpty: ready ? (dev.timeToEmpty || 0) : 0
    readonly property real timeToFull: ready ? (dev.timeToFull || 0) : 0
    readonly property real changeRate: ready ? Math.abs(dev.changeRate || 0) : 0
}
