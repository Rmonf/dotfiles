import QtQuick
import "../../config"
import "../../components"
import "../../services"

// Live spectrum shared by CavaVisualizer and MiniEqBars. Only the style in use is instantiated, and only while visible.
Loader {
    id: root

    required property int contentWidth
    required property int minBars
    required property real barsHeight
    required property real maxBarHeight
    required property real waveWidth
    required property real waveHeight
    required property real idleOpacity
    property bool tinted: false             // Draw everything in tintColor instead of the cover-art colors
    property color tintColor: "transparent"

    readonly property int barCount: Math.max(minBars, Math.floor((contentWidth + 1) / 3)) // 2px bars, 1px gaps

    active: visible
    sourceComponent: HostConfig.visualizerStyle === "wave" ? waveComp : barsComp

    // Style 1: Discrete EQ bars
    Component {
        id: barsComp

        Row {
            spacing: 1
            height: root.barsHeight

            Repeater {
                model: root.barCount

                delegate: Item {
                    required property int index

                    readonly property real level: {
                        const b = VisualizerService.smoothBands;
                        if (!b || b.length === 0) return 0.0;
                        const count = root.barCount;
                        const pos = (index / Math.max(1, count - 1)) * (b.length - 1);
                        const i0 = Math.floor(pos);
                        const i1 = Math.min(b.length - 1, i0 + 1);
                        const f = pos - i0;
                        return b[i0] * (1.0 - f) + b[i1] * f;
                    }
                    readonly property real targetH: 2.0 + Math.pow(level, 0.85) * (root.maxBarHeight - 2.0)
                    readonly property real bandT: index / Math.max(1, root.barCount - 1)

                    width: 2
                    height: parent.height

                    Rectangle {
                        width: parent.width
                        height: Math.round(parent.targetH)
                        radius: 1
                        anchors.verticalCenter: parent.verticalCenter
                        color: {
                            if (root.tinted) return root.tintColor;
                            if (!VisualizerService.hasSignal) return Theme.alpha(Theme.textOnSurface, root.idleOpacity);
                            return parent.bandT < 0.5
                                ? Theme.mixColor(MediaService.coverPrimary, MediaService.coverSecondary, parent.bandT * 2.0)
                                : Theme.mixColor(MediaService.coverSecondary, MediaService.coverTertiary, (parent.bandT - 0.5) * 2.0);
                        }

                        Behavior on color {
                            ColorAnimation { duration: 360 }
                        }
                    }
                }
            }
        }
    }

    // Style 2: Continuous wave
    Component {
        id: waveComp

        BarWave {
            width: root.waveWidth
            height: root.waveHeight
            color1: root.tinted ? root.tintColor : MediaService.coverTertiary
            color2: root.tinted ? root.tintColor : MediaService.coverSecondary
            color3: root.tinted ? root.tintColor : MediaService.coverPrimary
            idleColor: root.tinted
                ? Theme.alpha(root.tintColor, 0.65)
                : Theme.alpha(Theme.textOnSurface, root.idleOpacity)

            Behavior on waveScale { NumberAnimation { duration: Constants.animNormal; easing.type: Easing.OutCubic } }
        }
    }
}
