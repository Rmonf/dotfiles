import QtQuick
import "../config"

Item {
    id: root

    property real radius: Constants.radiusXl
    property bool elevated: false
    property bool accented: false
    property bool hovered: false
    property bool attachTop: false
    property bool animatingGeometry: false
    property bool shadowEnabled: true
    property real shadowSpread: shadowEnabled ? 12.0 : 0.0
    property real bevelWidth: HostConfig.glassBevelWidth
    // Added to bevelWidth without gliding, for callers that already animate it every frame
    property real bevelOffset: 0.0
    property real tintAlphaOverride: -1.0
    property real specularOverride: -1.0
    property real pointerGlowOverride: -1.0

    default property alias content: contentContainer.data

    readonly property color effectiveTint: accented ? Theme.primary : Theme.glassTintBase

    readonly property real effectiveTintAlpha: tintAlphaOverride >= 0
        ? tintAlphaOverride
        : accented
            ? Math.min(0.86, Theme.glassTintAlphaEffective + 0.08)
            : hovered
                ? Math.min(0.88, Theme.glassTintAlphaEffective + 0.04)
                : Theme.glassTintAlphaEffective

    readonly property real effectiveSpecular: specularOverride >= 0
        ? specularOverride
        : hovered
            ? HostConfig.glassSpecular * 1.12
            : HostConfig.glassSpecular

    readonly property real effectivePointerGlow: pointerGlowOverride >= 0
        ? pointerGlowOverride
        : HostConfig.glassPointerGlow

    readonly property bool trackPointer: effectivePointerGlow > 0.01

    // Passive pointer tracker: throttled to <= 30 Hz with 4px deadband to minimize Hyprland blur passes
    HoverHandler {
        id: pointerTracker
        enabled: root.trackPointer
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onPointChanged: {
            if (!hovered || !root.trackPointer) return;
            const nx = point.position.x;
            const ny = point.position.y;
            const dx = nx - root._lastPointerX;
            const dy = ny - root._lastPointerY;
            if ((dx * dx + dy * dy) < 16.0) return;
            const now = Date.now();
            if ((now - root._lastPointerMs) < 33) return;
            root._lastPointerMs = now;
            root._lastPointerX = nx;
            root._lastPointerY = ny;
            root._throttledPointerPos = Qt.vector2d(nx, ny);
        }
        onHoveredChanged: {
            if (hovered && root.trackPointer) {
                root._lastPointerMs = Date.now();
                root._lastPointerX = point.position.x;
                root._lastPointerY = point.position.y;
                root._throttledPointerPos = Qt.vector2d(point.position.x, point.position.y);
            }
        }
    }

    property real _lastPointerMs: 0
    property real _lastPointerX: -1000
    property real _lastPointerY: -1000
    property vector2d _throttledPointerPos: Qt.vector2d(0, 0)

    property real animatedPointerActive: (pointerTracker.hovered && root.trackPointer) ? 1.0 : 0.0
    Behavior on animatedPointerActive {
        NumberAnimation { duration: Constants.animNormal; easing.type: Easing.OutCubic }
    }

    ShaderEffect {
        id: glassShader
        anchors.fill: parent
        blending: true
        layer.enabled: !root.trackPointer && !root.animatingGeometry

        // Uniforms matching layout(std140, binding = 0) in shaders/liquidglass.frag
        property vector2d size: Qt.vector2d(width, height)
        property vector2d pointerPos: root._throttledPointerPos
        property color tintColor: root.effectiveTint
        property color accentColor: root.accented ? Theme.primary : Theme.tertiary
        property real cornerRadius: root.radius
        property real baseBevel: root.bevelWidth
        property real bevelWidth: baseBevel + root.bevelOffset
        property real tintAlpha: root.effectiveTintAlpha
        property real specularStrength: root.effectiveSpecular
        property real dispersion: HostConfig.glassDispersion
        property real pointerActive: root.animatedPointerActive
        property real shadowSpread: root.shadowSpread
        property real elevated: root.elevated ? 1.0 : 0.0
        property real rimThickness: HostConfig.glassRimThickness
        property real pointerGlow: root.effectivePointerGlow
        property real lightMode: Theme.isLight ? 1.0 : 0.0
        property real attachTop: root.attachTop ? 1.0 : 0.0

        Behavior on tintColor { ColorAnimation { duration: Constants.animNormal } }
        Behavior on tintAlpha { NumberAnimation { duration: Constants.animNormal; easing.type: Easing.OutCubic } }
        Behavior on specularStrength { NumberAnimation { duration: Constants.animFast } }
        Behavior on baseBevel { NumberAnimation { duration: Constants.animNormal; easing.type: Easing.OutCubic } }
        Behavior on dispersion { NumberAnimation { duration: Constants.animNormal; easing.type: Easing.OutCubic } }
        Behavior on rimThickness { NumberAnimation { duration: Constants.animNormal; easing.type: Easing.OutCubic } }
        Behavior on pointerGlow { NumberAnimation { duration: Constants.animNormal; easing.type: Easing.OutCubic } }
        Behavior on lightMode { NumberAnimation { duration: Constants.animNormal; easing.type: Easing.OutCubic } }

        fragmentShader: Qt.resolvedUrl("../shaders/liquidglass.frag.qsb?v=5")
    }

    Item {
        id: contentContainer
        anchors.fill: parent
        anchors.leftMargin: root.shadowSpread
        anchors.rightMargin: root.shadowSpread
        anchors.bottomMargin: root.shadowSpread
        anchors.topMargin: root.attachTop ? 0 : root.shadowSpread
    }
}
