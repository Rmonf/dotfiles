import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../config"
import "../../services"

PanelWindow {
    id: root

    readonly property int toastWidth: 320
    readonly property int shadowSpread: 10
    readonly property int visualGap: 8
    readonly property int maxViewportHeight: 680

    // Coordinate top-right alignment with Bar + GlassPopover + OsdOverlay
    readonly property int baseTopOffset: HostConfig.barVisible ? 48 : 16
    readonly property int osdClearance: OsdService.stackHeight > 0
        ? Math.ceil(OsdService.stackHeight + visualGap)
        : 0
    readonly property int rightBarMargin: HostConfig.barVisible
        ? (HostConfig.barMode === "islands" ? 16 : 220)
        : 16
    readonly property int rightSlideBleed: Math.min(34, Math.max(0, rightBarMargin - shadowSpread))

    property int _layoutRev: 0
    property real progressNowMs: Date.now()
    property real clockNowMs: Date.now()

    // Keeps "now / 1m / 2m" honest on toasts that stay up until dismissed
    Timer {
        interval: 30000
        repeat: true
        running: NotificationStore.hasPersistentToast
        onTriggered: root.clockNowMs = Date.now()
    }

    // Single shared <=30 Hz timer driving toast countdown bars (stops immediately when hovered/empty)
    Timer {
        id: progressTimer
        interval: 33
        repeat: true
        running: NotificationStore.hasRunningTimer
        triggeredOnStart: true
        onTriggered: root.progressNowMs = Date.now()
    }

    // Exact reactive visible height of stacked toasts (never overlaps, updates live if text/actions wrap)
    readonly property real stackTotalHeight: {
        void _layoutRev;
        const n = toastRepeater.count;
        if (n <= 0) return 0;
        let total = 0;
        for (let i = 0; i < n; i++) {
            const it = toastRepeater.itemAt(i);
            if (it) {
                if (total > 0) total += visualGap;
                total += it.height;
            }
        }
        return total;
    }

    // Highest keyboard need among the visible reply fields (see NotificationCard.replyKeyboard)
    readonly property int replyKeyboard: {
        void _layoutRev;
        let need = 0;
        for (let i = 0; i < toastRepeater.count; i++) {
            const it = toastRepeater.itemAt(i);
            if (it) need = Math.max(need, it.replyKeyboard);
        }
        return need;
    }

    color: "transparent"
    // Constant viewport height while active (unmounted when empty) prevents Wayland surface resize jitter
    implicitWidth: toastWidth + shadowSpread * 2 + rightSlideBleed
    implicitHeight: maxViewportHeight

    WlrLayershell.namespace: Constants.glassNamespacePrefix + "toasts"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    // Hyprland hands the keyboard to an OnDemand layer as soon as it maps, so stay at None until a
    // reply field is clicked. Exclusive takes focus at once; it drops to OnDemand when focus arrives.
    WlrLayershell.keyboardFocus: root.replyKeyboard === 2
        ? WlrKeyboardFocus.Exclusive
        : (root.replyKeyboard === 1 ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None)

    // Keep transparent area below active toasts 100% click-through
    mask: Region {
        Region {
            x: root.shadowSpread
            y: Math.round(stackContainer.y)
            width: root.toastWidth
            height: Math.max(0, Math.ceil(root.stackTotalHeight))
        }
    }

    anchors {
        top: true
        right: true
    }

    margins {
        top: Math.max(0, baseTopOffset - shadowSpread)
        right: Math.max(0, rightBarMargin - shadowSpread - rightSlideBleed)
    }

    Item {
        id: stackContainer
        x: root.shadowSpread
        y: root.shadowSpread + root.osdClearance
        width: root.toastWidth
        height: Math.max(1, root.maxViewportHeight - y)

        // Glide smoothly below/above OSDs on the GPU without Wayland margin jumps
        Behavior on y {
            NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
        }

        Repeater {
            id: toastRepeater
            model: NotificationStore.toasts

            onCountChanged: root._layoutRev++

            delegate: NotificationCard {
                id: card
                variant: "toast"
                cardWidth: root.toastWidth
                shadowSpread: root.shadowSpread
                uid: model.uid
                appName: model.appName
                summary: model.summary
                body: model.body
                iconSource: model.iconSource
                imageSource: model.imageSource
                urgency: model.urgency
                timestampMs: model.timestampMs
                nowMs: root.clockNowMs
                timerProgress: model.timeoutMs > 0
                    ? NotificationStore.toastProgress(model.uid, root.progressNowMs)
                    : -1.0
                hasActions: model.hasActions
                hasInlineReply: model.hasInlineReply
                inlineReplyPlaceholder: model.inlineReplyPlaceholder
                closing: model.closing
                rev: model.rev

                // Live cumulative y: mathematically prevents any overlap even when heights wrap or multiple arrive at once
                readonly property real targetY: {
                    void root._layoutRev;
                    let acc = 0;
                    for (let i = 0; i < index; i++) {
                        const prev = toastRepeater.itemAt(i);
                        if (prev) acc += prev.height + root.visualGap;
                    }
                    return acc;
                }

                x: 0
                y: targetY
                onHeightChanged: root._layoutRev++

                Behavior on y {
                    enabled: card._entered
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }

                onBodyClicked: (id) => NotificationStore.activateToast(id)
                onDismissClicked: (id) => NotificationStore.dismissToast(id)
                onActionClicked: (id, actionId) => actionId === "default"
                    ? NotificationStore.activateToast(id)
                    : NotificationStore.invokeAction(id, actionId)
                onReplySubmitted: (id, text) => NotificationStore.sendInlineReply(id, text)
            }
        }
    }
}
