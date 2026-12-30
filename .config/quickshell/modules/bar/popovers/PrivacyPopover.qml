import QtQuick
import QtQuick.Layouts
import "../../../config"
import "../../../components"
import "../../../services"

GlassPopover {
    id: root

    surfaceName: "popover-privacy"
    popoverWidth: 268

    readonly property bool captureActive: PrivacyService.anyActive
    onCaptureActiveChanged: {
        if (!captureActive && open) dismissRequested();
    }

    ColumnLayout {
        width: parent.width
        spacing: Constants.spaceMd

        RowLayout {
            Layout.fillWidth: true
            spacing: Constants.spaceSm

            Icon {
                icon: "shield"
                size: 18
                filled: true
                color: Theme.error
            }

            Text {
                text: "Active Capture"
                color: Theme.textOnSurface
                font.family: Constants.fontSans
                font.pixelSize: Constants.fontSizeMd
                font.weight: Font.DemiBold
                Layout.fillWidth: true
            }
        }

        GlassCard {
            visible: PrivacyService.screenShareActive
            variant: "well"
            title: "Screen Sharing"
            titleIcon: "screen_share"
            Layout.fillWidth: true
            padding: Constants.spaceSm

            Text {
                text: PrivacyService.screenApps.join(", ")
                textFormat: Text.PlainText
                color: Theme.textOnSurface
                font.family: Constants.fontSans
                font.pixelSize: Constants.fontSizeXs
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
        }

        GlassCard {
            visible: PrivacyService.cameraActive
            variant: "well"
            title: "Camera"
            titleIcon: "videocam"
            Layout.fillWidth: true
            padding: Constants.spaceSm

            Text {
                text: PrivacyService.camApps.join(", ")
                textFormat: Text.PlainText
                color: Theme.textOnSurface
                font.family: Constants.fontSans
                font.pixelSize: Constants.fontSizeXs
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
        }

        GlassCard {
            visible: PrivacyService.micActive
            variant: "well"
            title: "Microphone"
            titleIcon: "mic"
            Layout.fillWidth: true
            padding: Constants.spaceSm

            Text {
                text: PrivacyService.micApps.join(", ")
                textFormat: Text.PlainText
                color: Theme.textOnSurface
                font.family: Constants.fontSans
                font.pixelSize: Constants.fontSizeXs
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
        }
    }
}
