import QtQuick
import QtQuick.Layouts
import "../../config"
import "../../components"

Rectangle {
    id: root

    property string icon: ""
    property string label: ""
    property string value: ""

    Layout.fillWidth: true
    implicitHeight: 32
    radius: Constants.radiusSm
    color: Theme.glassControlFill

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        spacing: 8

        Icon { icon: root.icon; size: 15; filled: true; color: Theme.primary }
        Text {
            text: root.label
            color: Theme.textOnSurfaceVariant
            font.family: Constants.fontSans
            font.pixelSize: Constants.fontSizeXs
            font.weight: Font.Medium
        }
        Text {
            text: root.value
            textFormat: Text.PlainText
            color: Theme.textOnSurface
            font.family: Constants.fontMono
            font.pixelSize: Constants.fontSizeXs
            font.features: ({ "tnum": 1 })
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignRight
            Layout.fillWidth: true
        }
    }
}
