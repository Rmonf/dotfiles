import QtQuick
import "../config"
import "../services"

// Continuous GPU liquid-silk waveform in the cover-art colors (30 Hz from VisualizerService)
ShaderEffect {
    // Uniforms matching layout(std140, binding = 0) in shaders/barwave.frag
    property vector2d size: Qt.vector2d(width, height)
    property color color1: MediaService.coverTertiary
    property color color2: MediaService.coverSecondary
    property color color3: MediaService.coverPrimary
    required property color idleColor
    property vector4d bandsA: VisualizerService.bandsA
    property vector4d bandsB: VisualizerService.bandsB
    property real signal: VisualizerService.hasSignal ? 1.0 : 0.0
    property real phase: VisualizerService.wavePhase
    property real lightMode: Theme.isLight ? 1.0 : 0.0
    property real waveScale: HostConfig.barWaveScale

    Behavior on color1 { ColorAnimation { duration: 360 } }
    Behavior on color2 { ColorAnimation { duration: 360 } }
    Behavior on color3 { ColorAnimation { duration: 360 } }
    Behavior on signal { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

    blending: true
    fragmentShader: Qt.resolvedUrl("../shaders/barwave.frag.qsb?v=4")
}
