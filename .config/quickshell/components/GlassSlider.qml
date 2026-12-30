import QtQuick
import QtQuick.Layouts
import "../config"

Item {
    id: root

    property real from: 0.0
    property real to: 1.0
    property real value: 0.5
    property real stepSize: 0.0
    property string label: ""
    property string valueText: ""
    property string icon: ""
    property color accentColor: Theme.primary
    property color accentColorEnd: Theme.tertiary

    // Parent owns `value` binding; GlassSlider emits `moved` without breaking it.
    signal moved(real newValue)

    // Suppress thumb x-animation during initial layout / width resizes so thumbs never slide in from off-track
    property bool _layoutSettled: false

    Timer {
        id: settleTimer
        interval: 50
        repeat: false
        onTriggered: root._layoutSettled = true
    }

    Component.onCompleted: settleTimer.restart()

    WheelStepper { id: wheelStepper }

    readonly property real ratio: (to > from)
        ? Math.max(0, Math.min(1, (value - from) / (to - from)))
        : 0

    implicitWidth: 160
    implicitHeight: (label.length > 0 || valueText.length > 0) ? 44 : 22

    function emitForX(mx: real): void {
        const usable = Math.max(1, trackArea.width - thumb.width);
        const clamped = Math.max(0, Math.min(usable, mx - thumb.width * 0.5));
        let raw = from + (clamped / usable) * (to - from);
        if (stepSize > 0) {
            raw = Math.round((raw - from) / stepSize) * stepSize + from;
        }
        const finalVal = Math.max(from, Math.min(to, raw));
        if (Math.abs(finalVal - root.value) > 0.0001) {
            root.moved(finalVal);
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 6

        // Header row: icon + label + tabular monospace value
        RowLayout {
            visible: root.label.length > 0 || root.valueText.length > 0
            Layout.fillWidth: true
            spacing: 6

            Icon {
                visible: root.icon.length > 0
                icon: root.icon
                size: 15
                filled: true
                color: dragArea.containsMouse || dragArea.pressed
                    ? root.accentColor
                    : Theme.textOnSurfaceVariant
            }

            Text {
                text: root.label
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: Theme.textOnSurfaceVariant
                font.family: Constants.fontSans
                font.pixelSize: Constants.fontSizeXs
                font.weight: Font.Medium
                Layout.fillWidth: true
            }

            Text {
                visible: root.valueText.length > 0
                text: root.valueText
                color: Theme.textOnSurface
                font.family: Constants.fontMono
                font.pixelSize: Constants.fontSizeXs
                font.weight: Font.Medium
            }
        }

        // Sleek macOS Tahoe style liquid-glass track + floating capsule thumb
        Item {
            id: trackArea
            Layout.fillWidth: true
            implicitHeight: 20

            onWidthChanged: {
                root._layoutSettled = false;
                settleTimer.restart();
            }

            // Recessed translucent track
            Rectangle {
                id: track
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.right: parent.right
                height: 8
                radius: 4
                color: Theme.sliderTrackFill
                clip: true

                // Luminous accent fill ending cleanly at the thumb's center (never pokes past)
                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: thumb.x + thumb.width * 0.5
                    radius: 4
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: Theme.alpha(root.accentColor, 0.88) }
                        GradientStop { position: 1.0; color: Theme.alpha(root.accentColorEnd, 0.96) }
                    }
                }
            }

            // Glossy floating capsule thumb (consistent geometry from 0% to 100%)
            Rectangle {
                id: thumb
                width: dragArea.pressed ? 28 : 24
                height: dragArea.pressed ? 17 : 15
                radius: height / 2
                anchors.verticalCenter: parent.verticalCenter
                x: Math.round(root.ratio * Math.max(0, trackArea.width - width))
                color: dragArea.pressed ? Theme.sliderThumbFillPressed : Theme.sliderThumbFill
                border.width: 1
                border.color: Theme.sliderThumbBorder

                Behavior on width { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                Behavior on height { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                Behavior on x {
                    enabled: root._layoutSettled && !dragArea.pressed
                    NumberAnimation { duration: Constants.animNormal; easing.type: Easing.OutCubic }
                }

                // Concentric semi-transparent inner capsule that subtly lights up when dragged
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 3
                    radius: height * 0.5
                    readonly property color trackSpotColor: Theme.mixColor(root.accentColor, root.accentColorEnd, root.ratio)
                    color: dragArea.pressed
                        ? Theme.alpha(trackSpotColor, 0.60)
                        : (dragArea.containsMouse
                            ? Theme.alpha(trackSpotColor, 0.30)
                            : Theme.alpha(trackSpotColor, 0.0))

                    Behavior on color {
                        ColorAnimation { duration: 130 }
                    }
                }
            }

            MouseArea {
                id: dragArea
                anchors.fill: parent
                hoverEnabled: true
                preventStealing: true
                cursorShape: Qt.PointingHandCursor
                onPressed: (mouse) => root.emitForX(mouse.x)
                onPositionChanged: (mouse) => {
                    if (pressed) root.emitForX(mouse.x);
                }
                onWheel: (wheel) => {
                    const n = wheelStepper.steps(wheel);
                    if (n === 0) return;
                    const step = root.stepSize > 0 ? root.stepSize : (root.to - root.from) * 0.05;
                    const next = Math.max(root.from, Math.min(root.to, root.value + n * step));
                    if (Math.abs(next - root.value) > 0.0001) {
                        root.moved(next);
                    }
                }
            }
        }
    }
}
