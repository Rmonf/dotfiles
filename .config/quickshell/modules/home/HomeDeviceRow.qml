import QtQuick
import QtQuick.Layouts
import "../../config"
import "../../components"

Item {
    id: root

    property string icon: ""             // While it is not the current device
    property string label: ""
    property bool current: false
    property color accent: Theme.primary
    readonly property bool isHovered: rowMouse.containsMouse

    signal clicked()

    Layout.fillWidth: true
    implicitHeight: 36

    scale: rowMouse.pressed ? 0.99 : 1.0
    Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

    Rectangle {
        anchors.fill: parent
        radius: Constants.radiusSm
        color: Theme.glassControlFill
    }

    Rectangle {
        anchors.fill: parent
        radius: Constants.radiusSm
        opacity: root.current
            ? (root.isHovered ? (Theme.isLight ? 0.34 : 0.36) : (Theme.isLight ? 0.24 : 0.26))
            : (root.isHovered ? (Theme.isLight ? 0.16 : 0.18) : 0.0)
        visible: opacity > 0.005

        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: root.accent }
            GradientStop { position: 1.0; color: Theme.tertiary }
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        spacing: 10

        Icon {
            icon: root.current ? "check_circle" : root.icon
            size: 17
            filled: root.current || root.isHovered
            color: (root.current || root.isHovered) ? root.accent : Theme.textOnSurfaceVariant
        }

        Text {
            text: root.label
            textFormat: Text.PlainText
            color: Theme.textOnSurface
            font.family: Constants.fontSans
            font.pixelSize: Constants.fontSizeSm - 1
            font.weight: root.current ? Font.DemiBold : Font.Medium
            elide: Text.ElideRight
            Layout.fillWidth: true
        }

        Text {
            visible: root.current
            text: "Active"
            color: root.accent
            font.family: Constants.fontSans
            font.pixelSize: Constants.fontSizeXs
            font.weight: Font.DemiBold
        }
    }

    MouseArea {
        id: rowMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
