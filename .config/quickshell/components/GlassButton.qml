import QtQuick
import QtQuick.Layouts
import "../config"

Item {
    id: root

    property string label: ""
    property string icon: ""
    property bool active: false
    property bool glassStyle: false
    property bool iconOnly: label.length === 0
    property int iconSize: 18
    property int horizontalPadding: iconOnly ? 10 : 15
    property int verticalPadding: 8

    signal clicked()
    signal rightClicked()

    readonly property bool useShaderGlass: active || glassStyle
    readonly property color activeFg: Theme.isLight ? Theme.textOnPrimary : Theme.textOnSurface

    implicitWidth: row.implicitWidth + horizontalPadding * 2
    implicitHeight: Math.max(38, row.implicitHeight + verticalPadding * 2)

    scale: mouseArea.pressed ? 0.95 : (mouseArea.containsMouse ? 1.015 : 1.0)
    Behavior on scale {
        NumberAnimation { duration: 130; easing.type: Easing.OutCubic }
    }

    // Idle state: mode-aware borderless soft translucent pill (zero rigid outline)
    Rectangle {
        anchors.fill: parent
        visible: !root.useShaderGlass
        radius: height / 2
        color: mouseArea.containsMouse
            ? Theme.glassControlHover
            : Theme.glassControlFill

        Behavior on color {
            ColorAnimation { duration: Constants.animFast }
        }
    }

    // Active / floating control state: instantiated ONLY when useShaderGlass is true
    Loader {
        anchors.fill: parent
        active: root.useShaderGlass
        sourceComponent: Component {
            GlassSurface {
                radius: height / 2
                shadowEnabled: false
                shadowSpread: 0
                bevelWidth: 10
                accented: root.active
                tintAlphaOverride: root.active
                    ? (Theme.isLight ? 0.86 : 0.34)
                    : (Theme.isLight ? 0.65 : 0.20)
                specularOverride: root.active
                    ? HostConfig.glassSpecular * 1.02
                    : HostConfig.glassSpecular * 0.85
            }
        }
    }

    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: Constants.spaceSm

        Icon {
            visible: root.icon.length > 0
            icon: root.icon
            size: root.iconSize
            filled: root.active
            weight: 400
            color: root.active ? root.activeFg : Theme.textOnSurfaceVariant
        }

        Text {
            visible: root.label.length > 0
            text: root.label
            color: root.active ? root.activeFg : Theme.textOnSurfaceVariant
            font.family: Constants.fontSans
            font.pixelSize: Constants.fontSizeSm
            font.weight: Font.Medium
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: (mouse) => {
            if (mouse.button === Qt.RightButton)
                root.rightClicked();
            else
                root.clicked();
        }
    }
}
