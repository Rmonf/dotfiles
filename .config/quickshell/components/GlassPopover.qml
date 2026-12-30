import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "../config"

PanelWindow {
    id: root

    property bool open: false
    property var barWindows: []
    property int popoverWidth: 320
    property int contentPadding: Constants.spaceLg
    property real shadowSpread: 12
    property int topOffset: 44
    property int barEdgeMargin: 16
    property string align: "right"            // "left" | "center" | "right"
    property string surfaceName: "popover"
    property bool smoothHeight: false

    default property alias popoverContent: contentWrapper.data

    signal dismissRequested()

    // Latch alignment on open so a closing popover never jumps during fade-out
    property string _latchedAlign: "right"
    property bool _heightAnimArmed: false
    property int _windowHeight: 64

    Timer {
        id: heightArmTimer
        interval: 80
        repeat: false
        onTriggered: {
            if (root.open) root._heightAnimArmed = true;
        }
    }

    onOpenChanged: {
        if (open) {
            _latchedAlign = effectiveAlign;
            _heightAnimArmed = false;
            _windowHeight = totalHeight;
            heightArmTimer.restart();
        } else {
            heightArmTimer.stop();
            _heightAnimArmed = false;
        }
    }

    onTotalHeightChanged: {
        if (!smoothHeight || !_heightAnimArmed) {
            _windowHeight = totalHeight;
        } else if (totalHeight > _windowHeight) {
            // Never shrink the Wayland surface while open (avoids buffer-reallocation flash);
            // the Region mask keeps transparent space below the shrunken glass click-through.
            _windowHeight = totalHeight;
        }
    }

    readonly property string effectiveAlign: (HostConfig.popoverAlign === "left"
        || HostConfig.popoverAlign === "center"
        || HostConfig.popoverAlign === "right")
        ? HostConfig.popoverAlign
        : align

    readonly property int slideDistance: 6
    readonly property int visualTopOffset: Math.max(0, topOffset - shadowSpread)
    readonly property int totalWidth: popoverWidth + shadowSpread * 2
    readonly property int totalHeight: Math.max(64, contentWrapper.implicitHeight) + (contentPadding + shadowSpread) * 2
    property real animatedHeight: totalHeight
    readonly property bool isHeightAnimating: smoothHeight && Math.abs(animatedHeight - totalHeight) > 0.5

    Behavior on animatedHeight {
        enabled: root.smoothHeight && root._heightAnimArmed && root.open
        NumberAnimation { duration: 155; easing.type: Easing.OutCubic }
    }

    // Align the visible Liquid Glass border flush with the bar's outer border (or centered)
    readonly property real computedX: {
        const screenW = screen ? screen.width : 1920;
        const mode = open ? effectiveAlign : _latchedAlign;
        if (mode === "left") {
            return Math.max(0, barEdgeMargin - shadowSpread);
        }
        if (mode === "center") {
            return Math.max(0, (screenW - totalWidth) * 0.5);
        }
        // "right": right visible glass edge == screenW - barEdgeMargin
        return Math.max(0, Math.min(screenW - totalWidth, screenW - barEdgeMargin - popoverWidth - shadowSpread));
    }

    // When switching directly to another popover, hide the old one immediately
    // so two blurred glass surfaces never stack/ghost over each other.
    visible: open || (HostConfig.activePopover.length === 0 && panel.opacity > 0.01)
    color: "transparent"
    implicitWidth: totalWidth
    implicitHeight: (smoothHeight ? Math.max(totalHeight, _windowHeight) : totalHeight) + slideDistance

    WlrLayershell.namespace: Constants.glassNamespacePrefix + surfaceName
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    mask: Region {
        Region { item: glassArea }
    }

    anchors {
        top: true
        left: true
    }

    margins {
        top: visualTopOffset
        left: Math.round(computedX)
    }

    HyprlandFocusGrab {
        id: focusGrab
        active: root.open
        windows: {
            const list = [root];
            if (root.barWindows && root.barWindows.length > 0) {
                for (let i = 0; i < root.barWindows.length; i++) {
                    if (root.barWindows[i]) list.push(root.barWindows[i]);
                }
            }
            return list;
        }
        onCleared: {
            if (root.open) {
                root.dismissRequested();
            }
        }
    }

    Connections {
        target: Hyprland
        enabled: root.open

        function onRawEvent(event) {
            if (event.name === "workspace" || event.name === "workspacev2") {
                root.dismissRequested();
            }
        }
    }

    Item {
        id: keyCatcher
        anchors.fill: parent
        focus: root.open
        Keys.onEscapePressed: root.dismissRequested()

        // Click area: the visible glass without its transparent shadow margin.
        // Region only follows an item's own geometry, so this repeats panel's animated y and height.
        Item {
            id: glassArea
            x: panel.x + root.shadowSpread
            y: panel.y + root.shadowSpread
            width: panel.width - root.shadowSpread * 2
            height: panel.height - root.shadowSpread * 2
        }

        GlassSurface {
            id: panel
            x: 0
            y: root.open ? 0 : -root.slideDistance
            width: root.totalWidth
            height: root.smoothHeight ? root.animatedHeight : root.totalHeight
            elevated: true
            animatingGeometry: root.smoothHeight
            shadowSpread: root.shadowSpread
            radius: Math.min(HostConfig.glassCornerRadius, Constants.radiusLg + 2)

            opacity: root.open ? 1.0 : 0.0

            Behavior on opacity {
                NumberAnimation { duration: Constants.animFast; easing.type: Easing.OutCubic }
            }
            Behavior on y {
                NumberAnimation { duration: 170; easing.type: Easing.OutCubic }
            }

            Item {
                id: contentWrapper
                anchors.fill: parent
                anchors.margins: root.contentPadding
                clip: root.isHeightAnimating
                implicitHeight: childrenRect.height
            }
        }
    }
}
