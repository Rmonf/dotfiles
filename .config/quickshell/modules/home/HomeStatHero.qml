import QtQuick
import QtQuick.Layouts
import "../../config"
import "../../components"

GlassCard {
    id: root

    property string icon: ""
    property string name: ""
    property int percent: 0
    property string detail: ""

    variant: "well"
    Layout.fillWidth: true
    Layout.preferredWidth: 1
    Layout.minimumWidth: 0
    padding: Constants.spaceMd

    RowLayout {
        Layout.fillWidth: true
        spacing: Constants.spaceSm

        Icon {
            icon: root.icon
            size: 16
            filled: true
            color: root.percent >= 88 ? Theme.error : (root.percent >= 72 ? "#f59e0b" : Theme.primary)
        }

        Text {
            text: root.name
            textFormat: Text.PlainText
            color: Theme.textOnSurfaceVariant
            font.family: Constants.fontSans
            font.pixelSize: Constants.fontSizeXs
            font.weight: Font.DemiBold
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
    }

    Text {
        text: root.percent + "%"
        color: Theme.textOnSurface
        font.family: Constants.fontMono
        font.pixelSize: Constants.fontSizeXl + 2
        font.weight: Font.DemiBold
        font.features: ({ "tnum": 1 })
    }

    Text {
        text: root.detail
        color: Theme.textOnSurfaceVariant
        font.family: Constants.fontMono
        font.pixelSize: Constants.fontSizeXs - 1
        font.features: ({ "tnum": 1 })
        elide: Text.ElideRight
        Layout.fillWidth: true
    }
}
