import QtQuick
import QtQuick.Layouts
import "../../../config"
import "../../../components"
import "../../../services"

GlassPopover {
    id: root

    surfaceName: "popover-audio"
    popoverWidth: 320

    ColumnLayout {
        width: parent.width
        spacing: Constants.spaceMd

        // Output volume well
        GlassCard {
            variant: "well"
            wellFill: Theme.glassControlFill
            title: "Output"
            titleIcon: AudioService.volumeIcon
            Layout.fillWidth: true
            padding: Constants.spaceMd

            RowLayout {
                Layout.fillWidth: true
                spacing: Constants.spaceSm

                GlassButton {
                    icon: AudioService.volumeIcon
                    iconOnly: true
                    active: AudioService.muted
                    implicitWidth: 36
                    implicitHeight: 36
                    onClicked: AudioService.toggleMute()
                }

                GlassSlider {
                    Layout.fillWidth: true
                    from: 0.0
                    to: 1.0
                    stepSize: 0.02
                    value: Math.min(1.0, AudioService.volume)
                    label: AudioService.sinkName
                    valueText: AudioService.muted ? "Muted" : (AudioService.volumePercent + "%")
                    onMoved: (v) => AudioService.setVolume(v)
                }
            }

            // Output sink switcher
            ColumnLayout {
                visible: AudioService.sinks.length > 1
                Layout.fillWidth: true
                spacing: 4

                Repeater {
                    model: AudioService.sinks

                    delegate: DeviceRow {
                        isCurrent: AudioService.defaultSink && modelData.id === AudioService.defaultSink.id
                        idleIcon: "speaker"
                        accent: Theme.primary
                        onClicked: AudioService.setDefaultSink(modelData)
                    }
                }
            }
        }

        // Input microphone well
        GlassCard {
            visible: AudioService.defaultSource !== null
            variant: "well"
            wellFill: Theme.glassControlFill
            title: "Input"
            titleIcon: AudioService.micIcon
            Layout.fillWidth: true
            padding: Constants.spaceMd

            RowLayout {
                Layout.fillWidth: true
                spacing: Constants.spaceSm

                GlassButton {
                    icon: AudioService.micIcon
                    iconOnly: true
                    active: AudioService.micMuted
                    implicitWidth: 36
                    implicitHeight: 36
                    onClicked: AudioService.toggleMicMute()
                }

                GlassSlider {
                    Layout.fillWidth: true
                    from: 0.0
                    to: 1.0
                    stepSize: 0.02
                    value: Math.min(1.0, AudioService.micVolume)
                    label: AudioService.sourceName
                    valueText: AudioService.micMuted ? "Muted" : (AudioService.micPercent + "%")
                    accentColor: Theme.secondary
                    accentColorEnd: Theme.tertiary
                    onMoved: (v) => AudioService.setMicVolume(v)
                }
            }

            ColumnLayout {
                visible: AudioService.sources.length > 1
                Layout.fillWidth: true
                spacing: 4

                Repeater {
                    model: AudioService.sources

                    delegate: DeviceRow {
                        isCurrent: AudioService.defaultSource && modelData.id === AudioService.defaultSource.id
                        idleIcon: "mic"
                        accent: Theme.secondary
                        onClicked: AudioService.setDefaultSource(modelData)
                    }
                }
            }
        }
    }
}
