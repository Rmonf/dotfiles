import QtQuick
import QtQuick.Layouts
import "../../../config"
import "../../../components"
import "../../../services"

GlassPopover {
    id: root

    surfaceName: "popover-brightness"
    popoverWidth: 276

    ColumnLayout {
        width: parent.width
        spacing: Constants.spaceMd

        GlassCard {
            variant: "well"
            title: BrightnessService.isMock ? "Display Brightness (Preview)" : "Display Brightness"
            titleIcon: BrightnessService.brightnessIcon
            Layout.fillWidth: true
            padding: Constants.spaceMd

            GlassSlider {
                Layout.fillWidth: true
                from: 0.05
                to: 1.0
                stepSize: 0.05
                value: BrightnessService.level
                label: "Backlight"
                valueText: BrightnessService.percent + "%"
                accentColor: Theme.tertiary
                accentColorEnd: Theme.primary
                onMoved: (v) => BrightnessService.setLevel(v)
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: [25, 50, 75, 100]

                    delegate: GlassButton {
                        required property int modelData
                        Layout.fillWidth: true
                        label: modelData + "%"
                        active: Math.abs(BrightnessService.percent - modelData) <= 3
                        horizontalPadding: 6
                        verticalPadding: 5
                        implicitHeight: 30
                        onClicked: BrightnessService.setLevel(modelData / 100.0)
                    }
                }
            }
        }
    }
}
