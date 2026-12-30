import QtQuick
import QtQuick.Layouts
import "../config"

// Borderless subtle translucent group inside a Liquid Glass container (Apple HIG)
Rectangle {
    id: root

    property string variant: "well" // Has no effect; kept because callers still set it
    property string title: ""
    property string titleIcon: ""
    property int padding: Constants.spaceLg
    property color wellFill: Theme.glassWellFill

    default property alias cardContent: innerColumn.data

    implicitWidth: innerColumn.implicitWidth + padding * 2
    implicitHeight: innerColumn.implicitHeight + padding * 2

    radius: 20
    color: wellFill

    Behavior on color {
        ColorAnimation { duration: Constants.animFast }
    }

    ColumnLayout {
        id: innerColumn
        anchors.fill: parent
        anchors.margins: root.padding
        spacing: Constants.spaceMd

        // Hidden without a title, so the empty header takes no spacing
        Loader {
            active: root.title.length > 0 || root.titleIcon.length > 0
            visible: active
            Layout.fillWidth: true

            sourceComponent: RowLayout {
                spacing: Constants.spaceSm

                Icon {
                    visible: root.titleIcon.length > 0
                    icon: root.titleIcon
                    size: 17
                    filled: true
                    color: Theme.primary
                }

                Text {
                    visible: root.title.length > 0
                    text: root.title
                    color: Theme.textOnSurface
                    font.family: Constants.fontSans
                    font.pixelSize: Constants.fontSizeSm
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.25
                    Layout.fillWidth: true
                }
            }
        }
    }
}
