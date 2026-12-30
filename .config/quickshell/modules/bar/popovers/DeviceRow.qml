import QtQuick
import QtQuick.Layouts
import "../../../config"
import "../../../components"
import "../../../services"

// Output or input device in AudioPopover: the current one is lit, the others light up on hover
Item {
    id: deviceRow
    required property var modelData
    property bool isCurrent: false
    property string idleIcon: ""
    property color accent: Theme.primary
    readonly property bool isHovered: rowMouse.containsMouse

    signal clicked()

    Layout.fillWidth: true
    implicitHeight: 30

    scale: rowMouse.pressed ? 0.985 : 1.0
    Behavior on scale {
        NumberAnimation { duration: 90; easing.type: Easing.OutCubic }
    }

    Rectangle {
        anchors.fill: parent
        radius: Constants.radiusSm
        opacity: deviceRow.isCurrent
            ? (deviceRow.isHovered ? (Theme.isLight ? 0.32 : 0.34) : (Theme.isLight ? 0.22 : 0.24))
            : (deviceRow.isHovered ? (Theme.isLight ? 0.16 : 0.18) : 0.0)

        Behavior on opacity {
            NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
        }

        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: deviceRow.accent }
            GradientStop { position: 1.0; color: Theme.tertiary }
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        spacing: 8

        Icon {
            icon: deviceRow.isCurrent ? "check_circle" : deviceRow.idleIcon
            size: 15
            filled: deviceRow.isCurrent || deviceRow.isHovered
            color: (deviceRow.isCurrent || deviceRow.isHovered) ? deviceRow.accent : Theme.textOnSurfaceVariant
        }

        Text {
            text: AudioService.nodeLabel(deviceRow.modelData)
            textFormat: Text.PlainText
            color: (deviceRow.isCurrent || deviceRow.isHovered) ? Theme.textOnSurface : Theme.textOnSurfaceVariant
            font.family: Constants.fontSans
            font.pixelSize: Constants.fontSizeXs
            font.weight: deviceRow.isCurrent ? Font.DemiBold : Font.Normal
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
    }

    MouseArea {
        id: rowMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: deviceRow.clicked()
    }
}
