import QtQuick
import QtQuick.Layouts
import "../../config"
import "../../components"
import "../../services"

ColumnLayout {
    id: root

    spacing: Constants.spaceMd

    // Output Volume + Presets + Device Switcher
    GlassCard {
        variant: "well"
        title: "Output"
        titleIcon: AudioService.volumeIcon
        Layout.fillWidth: true
        Layout.fillHeight: true
        padding: Constants.spaceMd

        RowLayout {
            Layout.fillWidth: true
            spacing: Constants.spaceSm

            GlassButton {
                icon: AudioService.volumeIcon
                iconOnly: true
                active: AudioService.muted
                iconSize: 18
                implicitWidth: 38
                implicitHeight: 38
                Layout.alignment: Qt.AlignBottom
                onClicked: AudioService.toggleMute()
            }

            GlassSlider {
                Layout.fillWidth: true
                from: 0.0
                to: 1.0
                stepSize: 0.02
                value: AudioService.muted ? 0.0 : Math.min(1.0, AudioService.volume)
                label: AudioService.sinkName
                valueText: AudioService.muted ? "Muted" : (AudioService.volumePercent + "%")
                onMoved: (v) => AudioService.setVolume(v)

                // The muted slider sits at 0, so a wheel step from there would lose the stored volume
                MouseArea {
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                    height: 20
                    enabled: AudioService.muted
                    acceptedButtons: Qt.NoButton
                    onWheel: (event) => { if (mutedWheel.steps(event) > 0) AudioService.toggleMute(); }
                    WheelStepper { id: mutedWheel }
                }
            }
        }

        // Quick volume presets
        RowLayout {
            Layout.fillWidth: true
            spacing: Constants.spaceSm

            Repeater {
                model: [
                    { label: "Mute", val: 0.0 },
                    { label: "25%",  val: 0.25 },
                    { label: "50%",  val: 0.50 },
                    { label: "75%",  val: 0.75 },
                    { label: "100%", val: 1.00 }
                ]

                delegate: GlassButton {
                    required property var modelData
                    readonly property bool isMatch: modelData.val === 0.0
                        ? AudioService.muted
                        : (!AudioService.muted && Math.abs(AudioService.volume - modelData.val) < 0.03)

                    Layout.fillWidth: true
                    label: modelData.label
                    active: isMatch
                    horizontalPadding: 8
                    verticalPadding: 4
                    implicitHeight: 30
                    onClicked: {
                        if (modelData.val === 0.0) AudioService.toggleMute();
                        else AudioService.setVolume(modelData.val);
                    }
                }
            }
        }

        ColumnLayout {
            visible: AudioService.sinks.length > 0
            Layout.fillWidth: true
            spacing: 5

            Repeater {
                model: AudioService.sinks

                delegate: HomeDeviceRow {
                    required property var modelData
                    icon: "speaker"
                    label: AudioService.nodeLabel(modelData)
                    current: AudioService.defaultSink && modelData.id === AudioService.defaultSink.id
                    onClicked: AudioService.setDefaultSink(modelData)
                }
            }
        }
    }

    // Input Microphone + Device Switcher
    GlassCard {
        visible: AudioService.defaultSource !== null || AudioService.sources.length > 0
        variant: "well"
        title: "Input"
        titleIcon: AudioService.micIcon
        Layout.fillWidth: true
        Layout.fillHeight: true
        padding: Constants.spaceMd

        RowLayout {
            Layout.fillWidth: true
            spacing: Constants.spaceSm

            GlassButton {
                icon: AudioService.micIcon
                iconOnly: true
                active: AudioService.micMuted
                iconSize: 18
                implicitWidth: 38
                implicitHeight: 38
                Layout.alignment: Qt.AlignBottom
                onClicked: AudioService.toggleMicMute()
            }

            GlassSlider {
                Layout.fillWidth: true
                from: 0.0
                to: 1.0
                stepSize: 0.02
                value: AudioService.micMuted ? 0.0 : Math.min(1.0, AudioService.micVolume)
                label: AudioService.sourceName
                valueText: AudioService.micMuted ? "Muted" : (AudioService.micPercent + "%")
                accentColor: Theme.secondary
                accentColorEnd: Theme.tertiary
                onMoved: (v) => AudioService.setMicVolume(v)

                // The muted slider sits at 0, so a wheel step from there would lose the stored volume
                MouseArea {
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                    height: 20
                    enabled: AudioService.micMuted
                    acceptedButtons: Qt.NoButton
                    onWheel: (event) => { if (micMutedWheel.steps(event) > 0) AudioService.toggleMicMute(); }
                    WheelStepper { id: micMutedWheel }
                }
            }
        }

        ColumnLayout {
            visible: AudioService.sources.length > 0
            Layout.fillWidth: true
            spacing: 5

            Repeater {
                model: AudioService.sources

                delegate: HomeDeviceRow {
                    required property var modelData
                    icon: "mic"
                    label: AudioService.nodeLabel(modelData)
                    current: AudioService.defaultSource && modelData.id === AudioService.defaultSource.id
                    accent: Theme.secondary
                    onClicked: AudioService.setDefaultSource(modelData)
                }
            }
        }
    }
}
