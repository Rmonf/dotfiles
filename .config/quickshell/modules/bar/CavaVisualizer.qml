import QtQuick
import "../../config"

Item {
    id: root

    property int pillHeight: 26
    property int horizontalPadding: 8

    signal leftClicked()
    signal rightClicked()

    readonly property int contentWidth: HostConfig.barVizWidth

    implicitHeight: pillHeight
    implicitWidth: contentWidth + horizontalPadding * 2

    Behavior on implicitWidth {
        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
    }

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: mouseArea.containsMouse ? Theme.glassControlHover : Theme.glassControlFill

        Behavior on color {
            ColorAnimation { duration: Constants.animFast }
        }
    }

    SpectrumCore {
        anchors.centerIn: parent
        contentWidth: root.contentWidth
        minBars: 5
        barsHeight: 16
        maxBarHeight: 16
        waveWidth: root.contentWidth + 4
        waveHeight: 22
        idleOpacity: 0.42
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor

        onClicked: (mouse) => {
            if (mouse.button === Qt.RightButton) {
                root.rightClicked();
            } else {
                root.leftClicked();
            }
        }
    }
}
