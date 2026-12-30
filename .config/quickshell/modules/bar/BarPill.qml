import QtQuick
import QtQuick.Layouts
import "../../config"
import "../../components"

Item {
    id: root

    property string widgetId: ""
    property string icon: ""
    property string text: ""
    property bool mono: false
    property bool active: false
    property bool alert: false
    property color alertColor: Theme.error
    property bool badgeDot: false
    property color badgeColor: Theme.primary
    property bool interactive: true
    property color activeGradStart: Theme.primary
    property color activeGradEnd: Theme.tertiary
    property color activeFgColor: "#ffffff"
    property int iconSize: 15
    property int horizontalPadding: (text.length > 0 && icon.length > 0) ? 9 : (text.length > 0 ? 10 : 7)
    property int leftPadding: horizontalPadding
    property int rightPadding: horizontalPadding
    property int maxTextWidth: 0
    property int pillHeight: 26

    property alias leadingContent: leadingSlot.data
    default property alias customContent: customSlot.data

    signal leftClicked(string section)
    signal rightClicked(string section)
    signal middleClicked()
    signal wheeled(int steps)

    readonly property bool hovered: mouseArea.containsMouse
    readonly property color activeFg: activeFgColor
    readonly property color idleFg: alert ? alertColor : Theme.textOnSurface
    readonly property color fgColor: active ? activeFg : idleFg

    implicitHeight: pillHeight
    implicitWidth: contentRow.implicitWidth + leftPadding + rightPadding

    scale: (interactive && mouseArea.pressed) ? 0.96 : 1.0
    Behavior on scale {
        NumberAnimation { duration: 100; easing.type: Easing.OutCubic }
    }

    // Walks up the parent chain to inherit "left" | "center" | "right" from BarLeft/Center/Right
    function detectSection(): string {
        let p = root.parent;
        while (p) {
            if (p.barSection === "left" || p.barSection === "center" || p.barSection === "right") {
                return p.barSection;
            }
            p = p.parent;
        }
        return "center";
    }

    // Idle / hover / alert capsule backing
    Rectangle {
        anchors.fill: parent
        radius: height / 2
        opacity: root.active ? 0.0 : 1.0
        color: {
            if (root.alert) {
                return Theme.alpha(root.alertColor, root.hovered ? 0.26 : 0.16);
            }
            if (root.interactive && root.hovered) {
                return Theme.glassControlHover;
            }
            return Theme.glassControlFill;
        }

        Behavior on opacity {
            NumberAnimation { duration: Constants.animFast; easing.type: Easing.OutCubic }
        }
        Behavior on color {
            ColorAnimation { duration: Constants.animFast }
        }
    }

    // Active gradient capsule matching the active workspace pill (native rounded Rectangle, zero FBO)
    Rectangle {
        anchors.fill: parent
        radius: height / 2
        opacity: root.active ? 1.0 : 0.0
        visible: opacity > 0.005

        Behavior on opacity {
            NumberAnimation { duration: Constants.animFast; easing.type: Easing.OutCubic }
        }

        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop {
                position: 0.0
                color: Theme.isLight ? Theme.mixColor(root.activeGradStart, "#ffffff", 0.22) : root.activeGradStart
            }
            GradientStop {
                position: 1.0
                color: Theme.isLight ? Theme.mixColor(root.activeGradEnd, "#ffffff", 0.22) : root.activeGradEnd
            }
        }
    }

    RowLayout {
        id: contentRow
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        anchors.leftMargin: root.leftPadding
        spacing: 6

        Row {
            id: leadingSlot
            visible: children.length > 0
            spacing: 4
            Layout.alignment: Qt.AlignVCenter
        }

        Icon {
            visible: root.icon.length > 0
            icon: root.icon
            size: root.iconSize
            filled: root.active || root.alert
            weight: 450
            color: root.fgColor
        }

        Text {
            visible: root.text.length > 0
            text: root.text
            textFormat: Text.PlainText
            color: root.fgColor
            font.family: HostConfig.fontFor(root.widgetId, "")
            font.pixelSize: Constants.fontSizeSm
            font.weight: Font.Medium
            font.features: root.mono ? ({ "tnum": 1 }) : ({})
            elide: Text.ElideRight
            Layout.maximumWidth: root.maxTextWidth > 0 ? root.maxTextWidth : Number.POSITIVE_INFINITY
        }

        Row {
            id: customSlot
            visible: children.length > 0
            spacing: 4
            Layout.alignment: Qt.AlignVCenter
        }
    }

    Rectangle {
        visible: root.badgeDot && !root.active
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: 4
        anchors.rightMargin: 4
        width: 5
        height: 5
        radius: 2.5
        color: root.badgeColor

        Behavior on color {
            ColorAnimation { duration: Constants.animFast }
        }
    }

    WheelStepper { id: wheelStepper }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        enabled: root.interactive
        hoverEnabled: root.interactive
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: root.interactive ? Qt.PointingHandCursor : Qt.ArrowCursor

        onClicked: (mouse) => {
            const sec = root.detectSection();
            if (mouse.button === Qt.RightButton) {
                root.rightClicked(sec);
            } else if (mouse.button === Qt.MiddleButton) {
                root.middleClicked();
            } else {
                root.leftClicked(sec);
            }
        }

        onWheel: (wheel) => {
            const n = wheelStepper.steps(wheel);
            if (n !== 0) root.wheeled(n);
        }
    }
}
