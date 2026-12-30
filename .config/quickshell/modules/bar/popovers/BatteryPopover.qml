import QtQuick
import QtQuick.Layouts
import "../../../config"
import "../../../components"
import "../../../services"

GlassPopover {
    id: root

    surfaceName: "popover-battery"
    popoverWidth: 268

    ColumnLayout {
        width: parent.width
        spacing: Constants.spaceMd

        GlassCard {
            variant: "well"
            Layout.fillWidth: true
            padding: Constants.spaceMd

            RowLayout {
                Layout.fillWidth: true
                spacing: Constants.spaceMd

                Icon {
                    icon: PowerService.batteryIcon
                    size: 28
                    filled: true
                    color: PowerService.isLow ? Theme.error : Theme.primary
                }

                ColumnLayout {
                    spacing: 2
                    Layout.fillWidth: true

                    Text {
                        text: PowerService.percentage + "%"
                        color: Theme.textOnSurface
                        font.family: Constants.fontMono
                        font.pixelSize: Constants.fontSizeXl
                        font.weight: Font.DemiBold
                    }

                    Text {
                        text: PowerService.statusText
                        color: Theme.textOnSurfaceVariant
                        font.family: Constants.fontSans
                        font.pixelSize: Constants.fontSizeXs
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
            }

            // Clean charge bar
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 8
                radius: 4
                color: Theme.sliderTrackFill
                clip: true

                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: parent.width * Math.max(0, Math.min(1, PowerService.percentage / 100.0))
                    radius: 4
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop {
                            position: 0.0
                            color: PowerService.isLow ? Theme.alpha(Theme.error, 0.88) : Theme.alpha(Theme.primary, 0.88)
                        }
                        GradientStop {
                            position: 1.0
                            color: PowerService.isLow ? Theme.error : Theme.alpha(Theme.tertiary, 0.96)
                        }
                    }

                    Behavior on width {
                        NumberAnimation { duration: Constants.animNormal; easing.type: Easing.OutCubic }
                    }
                }
            }

            RowLayout {
                visible: PowerService.watts > 0.05
                Layout.fillWidth: true

                Text {
                    text: PowerService.charging ? "Charge rate" : "Power draw"
                    color: Theme.textOnSurfaceVariant
                    font.family: Constants.fontSans
                    font.pixelSize: Constants.fontSizeXs
                    Layout.fillWidth: true
                }

                Text {
                    text: PowerService.watts.toFixed(1) + " W"
                    color: Theme.textOnSurface
                    font.family: Constants.fontMono
                    font.pixelSize: Constants.fontSizeXs
                    font.weight: Font.Medium
                }
            }
        }
    }
}
