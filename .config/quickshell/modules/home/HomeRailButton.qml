import QtQuick
import QtQuick.Layouts
import "../../config"
import "../../components"

Item {
    id: root

    property string icon: ""
    property bool selected: false
    property bool badgeDot: false
    property color badgeColor: Theme.primary

    signal clicked()

    readonly property bool isHovered: rMouse.containsMouse

    Layout.alignment: Qt.AlignHCenter
    implicitWidth: 42
    implicitHeight: 42

    scale: rMouse.pressed ? 0.93 : 1.0
    Behavior on scale { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }

    Rectangle {
        anchors.fill: parent
        radius: 13
        color: root.isHovered && !root.selected ? Theme.glassControlHover : "transparent"

        Behavior on color { ColorAnimation { duration: Constants.animFast } }
    }

    Rectangle {
        anchors.fill: parent
        radius: 13
        opacity: root.selected ? (Theme.isLight ? 0.92 : 0.88) : 0.0
        visible: opacity > 0.005

        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: Theme.primary }
            GradientStop { position: 1.0; color: Theme.tertiary }
        }
    }

    Icon {
        anchors.centerIn: parent
        icon: root.icon
        size: 20
        filled: root.selected || root.isHovered
        color: root.selected
            ? (Theme.isLight ? Theme.textOnPrimary : "#0b1018")
            : (root.isHovered ? Theme.textOnSurface : Theme.textOnSurfaceVariant)
    }

    Rectangle {
        visible: root.badgeDot && !root.selected
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: 7
        width: 6
        height: 6
        radius: 3
        color: root.badgeColor
    }

    MouseArea {
        id: rMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
