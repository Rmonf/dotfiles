import QtQuick
import "../config"

// Horizontal gradient rim along the bottom edge with a soft upward bloom (single pass, zero FBO)
ShaderEffect {
    // Uniforms matching layout(std140, binding = 0) in shaders/edgeglow.frag
    property vector2d size: Qt.vector2d(width, height)
    required property color colorStart
    required property color colorEnd
    required property real glowStrength
    property real lineThickness: 2.0
    property real lightMode: Theme.isLight ? 1.0 : 0.0

    blending: true
    fragmentShader: Qt.resolvedUrl("../shaders/edgeglow.frag.qsb")
}
