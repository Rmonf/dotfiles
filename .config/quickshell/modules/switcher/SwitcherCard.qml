import QtQuick
import Quickshell.Wayland
import Quickshell.Widgets
import "../../config"
import "../../components"

Item {
    id: root

    property var windowData: null
    property int cardIndex: 0
    property int selectedIndex: 0
    property int totalCount: 1
    property int cardWidth: 448
    property int cardHeight: 296
    property real shadowSpread: 14
    property real cardTopY: 18
    property bool panelEntered: false
    property int captureRange: -1           // Cards this far from the front may take a thumbnail
    property color accentStart: Theme.primary
    property color accentEnd: Theme.tertiary

    signal cardClicked(int idx)
    signal closeClicked(int idx)

    // Signed circular offset from the selected front card:
    // 0 = front/selected, -1/-2 = left depth slots, +1/+2 = right depth slots
    readonly property int relPos: {
        const n = Math.max(1, totalCount);
        if (n <= 1) return 0;
        if (n === 2) return (cardIndex === selectedIndex) ? 0 : 1;
        let d = cardIndex - selectedIndex;
        const half = n / 2.0;
        while (d > half) d -= n;
        while (d <= -half) d += n;
        return d;
    }

    readonly property int absD: Math.abs(relPos)
    readonly property int signD: relPos < 0 ? -1 : (relPos > 0 ? 1 : 0)
    readonly property bool isSelected: relPos === 0
    readonly property bool isVisibleSlot: absD <= 2
    readonly property bool isHovered: cardHover.hovered

    // Once captured, a thumbnail stays until its card leaves the fan
    readonly property bool _mayCapture: absD <= captureRange
    property bool _capture: false
    on_MayCaptureChanged: if (_mayCapture) _capture = true
    onAbsDChanged: if (absD > 3) _capture = false

    // Track wrap-around jumps (e.g. -2 <-> +2) so wrapping cards tuck behind both flank layers
    property int _prevRelPos: relPos
    property bool _wrappingBehind: false

    Timer {
        id: wrapResetTimer
        interval: 210
        repeat: false
        onTriggered: root._wrappingBehind = false
    }

    onRelPosChanged: {
        if (Math.abs(relPos - _prevRelPos) > 2) {
            _wrappingBehind = true;
            wrapResetTimer.restart();
        }
        _prevRelPos = relPos;
    }

    // Depth fan geometry
    readonly property real targetOffsetX: {
        if (absD === 0) return 0;
        if (absD === 1) return signD * 322;
        if (absD === 2) return signD * 536;
        return signD * 640;
    }

    readonly property real targetOffsetY: {
        if (absD === 0) return 0;
        if (absD === 1) return 10;
        if (absD === 2) return 20;
        return 28;
    }

    readonly property real targetScale: {
        if (!panelEntered) return isSelected ? 0.94 : 0.80;
        if (absD === 0) return 1.0;
        if (absD === 1) return 0.84;
        if (absD === 2) return 0.70;
        return 0.58;
    }

    readonly property real targetTiltY: {
        if (absD === 0) return 0;
        if (absD === 1) return -signD * 13;
        if (absD === 2) return -signD * 21;
        return -signD * 26;
    }

    readonly property real targetOpacity: {
        if (!panelEntered) return 0.0;
        if (_wrappingBehind && totalCount >= 5) return 0.22;
        if (absD === 0) return 1.0;
        if (absD === 1) return isHovered ? 0.96 : 0.88;
        if (absD === 2) return isHovered ? 0.86 : 0.70;
        return 0.0;
    }

    readonly property string iconSource: (windowData && windowData.iconSource) ? windowData.iconSource : ""

    width: cardWidth
    height: cardHeight
    z: _wrappingBehind ? 50 : (100 - absD * 10)
    visible: opacity > 0.01

    property real animatedOffsetX: targetOffsetX
    property real animatedOffsetY: targetOffsetY
    property real animatedTiltY: targetTiltY

    opacity: targetOpacity
    scale: targetScale

    Behavior on animatedOffsetX {
        enabled: root.panelEntered
        NumberAnimation { duration: 210; easing.type: Easing.OutCubic }
    }
    Behavior on animatedOffsetY {
        enabled: root.panelEntered
        NumberAnimation { duration: 210; easing.type: Easing.OutCubic }
    }
    Behavior on animatedTiltY {
        enabled: root.panelEntered
        NumberAnimation { duration: 210; easing.type: Easing.OutCubic }
    }
    Behavior on scale {
        NumberAnimation { duration: root.panelEntered ? 200 : 120; easing.type: Easing.OutCubic }
    }
    Behavior on opacity {
        NumberAnimation { duration: root.panelEntered ? 180 : 110; easing.type: Easing.OutCubic }
    }

    x: Math.round((parent ? (parent.width - width) * 0.5 : 0) + animatedOffsetX)
    y: Math.round(cardTopY + animatedOffsetY)

    transform: Rotation {
        origin.x: root.width * 0.5
        origin.y: root.height * 0.5
        axis { x: 0; y: 1; z: 0 }
        angle: root.animatedTiltY
    }

    HoverHandler {
        id: cardHover
        enabled: root.isVisibleSlot
    }

    // Individual standalone Liquid Glass surface for this window card
    GlassSurface {
        anchors.fill: parent
        anchors.margins: -root.shadowSpread
        radius: Math.min(HostConfig.glassCornerRadius, 22)
        shadowSpread: root.shadowSpread
        bevelWidth: Math.min(HostConfig.glassBevelWidth, 16)
        elevated: root.isSelected
        hovered: root.isSelected || root.isHovered
        // Keep pointerGlow off so each card caches cleanly as a GPU layer during 3D cycling
        pointerGlowOverride: 0.0
        specularOverride: root.isSelected
            ? Math.min(1.0, HostConfig.glassSpecular * 1.25)
            : HostConfig.glassSpecular * 0.78
    }

    // Click to select & commit, middle-click to close window
    MouseArea {
        anchors.fill: parent
        enabled: root.isVisibleSlot
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onClicked: (mouse) => {
            if (mouse.button === Qt.MiddleButton) {
                root.closeClicked(root.cardIndex);
            } else {
                root.cardClicked(root.cardIndex);
            }
        }
    }

    // Full-card framed single-shot window thumbnail (live: false per Section 9)
    ClippingRectangle {
        id: previewFrame
        anchors.fill: parent
        anchors.margins: 8
        radius: 15
        color: Theme.previewFill

        // Fallback centered app icon while snapshot captures or if window has no buffer
        Item {
            anchors.centerIn: parent
            width: 64
            height: 64
            visible: !screencopy.hasContent

            Image {
                id: fallbackIconImg
                anchors.fill: parent
                source: (!screencopy.hasContent && root.absD <= 2) ? root.iconSource : ""
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                cache: false
                sourceSize: Qt.size(128, 128)
                visible: source.toString().length > 0 && status === Image.Ready
            }

            Icon {
                anchors.centerIn: parent
                visible: !fallbackIconImg.visible
                icon: "web_asset"
                size: 40
                color: Theme.textOnSurfaceVariant
            }
        }

        ScreencopyView {
            id: screencopy
            anchors.centerIn: parent
            captureSource: (root._capture && root.windowData && root.windowData.wayland)
                ? root.windowData.wayland
                : null
            live: false
            paintCursor: false

            readonly property real srcW: sourceSize.width > 0 ? sourceSize.width : 16
            readonly property real srcH: sourceSize.height > 0 ? sourceSize.height : 10
            readonly property real fitScale: Math.min(previewFrame.width / srcW, previewFrame.height / srcH)

            width: Math.max(1, Math.round(srcW * fitScale))
            height: Math.max(1, Math.round(srcH * fitScale))
            opacity: hasContent ? 1.0 : 0.0

            Behavior on opacity {
                NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
            }
        }

        // Subtle dim scrim over receding background cards so the front card pops cleanly
        Rectangle {
            anchors.fill: parent
            color: Theme.previewScrim
            opacity: root.isSelected ? 0.0 : (root.absD === 1 ? 0.55 : 0.88)
            visible: opacity > 0.01

            Behavior on opacity {
                NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
            }
        }

        // App icon overlapped cleanly in the bottom-left corner of the preview
        Rectangle {
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.margins: 10
            width: 40
            height: 40
            radius: 12
            color: Theme.previewBadgeFill

            Image {
                id: cornerIconImg
                anchors.centerIn: parent
                width: 26
                height: 26
                source: root.absD <= 3 ? root.iconSource : ""
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                cache: false
                sourceSize: Qt.size(52, 52)
                visible: source.toString().length > 0 && status === Image.Ready
            }

            Icon {
                anchors.centerIn: parent
                visible: !cornerIconImg.visible
                icon: "web_asset"
                size: 22
                color: root.isSelected ? root.accentStart : Theme.textOnSurfaceVariant
            }
        }

        // Subtle hover-only close button in top-right corner
        Item {
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: 10
            width: 24
            height: 24
            opacity: root.isHovered ? 1.0 : 0.0
            visible: opacity > 0.01

            Behavior on opacity {
                NumberAnimation { duration: 100 }
            }

            Rectangle {
                anchors.fill: parent
                radius: 12
                color: closeMouse.containsMouse
                    ? Theme.alpha(Theme.error, 0.88)
                    : Theme.overlayFill

                Behavior on color { ColorAnimation { duration: 100 } }
            }

            Icon {
                anchors.centerIn: parent
                icon: "close"
                size: 14
                color: Theme.overlayInk
            }

            MouseArea {
                id: closeMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.closeClicked(root.cardIndex)
            }
        }
    }

    // Seamless 2D horizontally gradiented bottom rim + soft upward bloom on the selected card
    EdgeGlow {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        anchors.bottomMargin: 1
        height: 22
        opacity: root.isSelected ? 1.0 : 0.0
        visible: opacity > 0.01

        Behavior on opacity {
            NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
        }

        colorStart: root.accentStart
        colorEnd: root.accentEnd
        glowStrength: Theme.isLight ? 0.22 : 0.28
    }
}
