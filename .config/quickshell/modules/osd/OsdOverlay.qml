import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../config"
import "../../services"

PanelWindow {
    id: root

    // "right": volume/mic/brightness/toggles/privacy | "left": media player OSD below left bar widget
    property string side: "right"

    readonly property bool isLeft: side === "left"
    readonly property int pillWidth: HostConfig.osdWidth
    readonly property int shadowSpread: 10
    readonly property int maxStackHeight: isLeft ? 104 : 240

    // Match Bar.qml + GlassPopover.qml outer border alignment on whichever side owns this overlay
    readonly property int topVisualOffset: HostConfig.barVisible ? 48 : 16
    readonly property int edgeBarMargin: HostConfig.barVisible
        ? (HostConfig.barMode === "islands" ? 16 : 220)
        : 16
    readonly property int slideBleed: Math.min(28, Math.max(0, edgeBarMargin - shadowSpread))

    property real progressNowMs: Date.now()

    // Single shared <=30 Hz countdown ticker (only exists while this LazyLoader overlay is mounted)
    Timer {
        interval: 33
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: root.progressNowMs = Date.now()
    }

    color: "transparent"
    // Constant viewport height while active (unmounted when empty) prevents Wayland surface resize jitter
    implicitWidth: pillWidth + shadowSpread * 2 + slideBleed
    implicitHeight: maxStackHeight

    WlrLayershell.namespace: Constants.glassNamespacePrefix + (isLeft ? "osd-left" : "osd")
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    // 100% click-through overlay
    mask: Region {}

    anchors {
        top: true
        left: root.isLeft
        right: !root.isLeft
    }

    margins {
        top: Math.max(0, topVisualOffset - shadowSpread)
        left: root.isLeft ? Math.max(0, edgeBarMargin - shadowSpread - slideBleed) : 0
        right: !root.isLeft ? Math.max(0, edgeBarMargin - shadowSpread - slideBleed) : 0
    }

    Item {
        x: root.isLeft ? (root.slideBleed + root.shadowSpread) : root.shadowSpread
        y: root.shadowSpread
        width: root.pillWidth
        height: root.maxStackHeight - root.shadowSpread

        Repeater {
            model: root.isLeft ? OsdService.leftModel : OsdService.model

            delegate: OsdPill {
                id: pill
                pillWidth: root.pillWidth
                shadowSpread: root.shadowSpread
                exitDirection: root.isLeft ? "left" : "right"
                kind: model.kind
                icon: model.icon
                title: model.title
                subtitle: model.subtitle
                valueText: model.valueText
                progress: model.progress
                active: model.active
                tone: model.tone
                artUrl: model.artUrl
                closing: model.closing
                timerProgress: OsdService.progressFor(model.osdKey, root.progressNowMs)

                x: 0
                y: index * (OsdService.pillHeight + OsdService.pillGap)

                Behavior on y {
                    enabled: pill._entered
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }
            }
        }
    }
}
