pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import "../../config"
import "../../components"

Item {
    id: root

    required property var itemData
    property bool selected: false
    property bool confirming: false
    property bool allowHover: true
    property bool animateIcon: true   // Off while the row is given new data, so its icon does not fade
    property color accentColor: Theme.primary

    signal hovered()
    signal activated(bool shiftHeld)
    signal deleted()

    readonly property color effectiveAccent: confirming ? Theme.error : accentColor
    readonly property color secondaryAccent: Theme.mixColor(effectiveAccent, Theme.tertiary, 0.45)
    readonly property string effectiveBadge: confirming
        ? "Confirm?"
        : ((itemData && itemData.badgeText) ? itemData.badgeText : (itemData && itemData.runInTerminal ? "Term" : ""))

    height: 50

    // Selected state: smooth mode-accented translucent gradient (native Rectangle, no FBO)
    Rectangle {
        anchors.fill: parent
        radius: 13
        visible: root.selected
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: Theme.alpha(root.effectiveAccent, Theme.isLight ? 0.24 : 0.28) }
            GradientStop { position: 1.0; color: Theme.alpha(root.secondaryAccent, Theme.isLight ? 0.15 : 0.20) }
        }
    }

    // Hover state when not selected
    Rectangle {
        anchors.fill: parent
        radius: 13
        visible: !root.selected && root.allowHover && rowMouse.containsMouse
        color: Theme.glassWellHover
    }

    // Crisp left accent bar on selected row
    Rectangle {
        visible: root.selected
        anchors.left: parent.left
        anchors.leftMargin: 5
        anchors.verticalCenter: parent.verticalCenter
        width: 3
        height: 24
        radius: 1.5
        color: root.effectiveAccent
    }

    HoverHandler {
        id: rowHover
    }

    // Below the content so the inline delete button gets its own clicks
    MouseArea {
        id: rowMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPositionChanged: root.hovered()
        onClicked: (mouse) => {
            const shift = (mouse.modifiers & Qt.ShiftModifier) !== 0;
            root.activated(shift);
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 12
        spacing: 12

        // Leading icon or widescreen thumbnail slot
        Item {
            readonly property bool hasThumb: Boolean(root.itemData && root.itemData.thumbSource)
            Layout.preferredWidth: hasThumb ? 54 : 34
            Layout.preferredHeight: 34

            Loader {
                anchors.fill: parent
                active: parent.hasThumb
                sourceComponent: thumbComponent
            }

            Rectangle {
                anchors.fill: parent
                radius: 9
                color: root.selected
                    ? Theme.alpha(root.effectiveAccent, Theme.isLight ? 0.16 : 0.20)
                    : Theme.glassControlFill
                visible: !parent.hasThumb && !appIcon.visible
            }

            IconImage {
                id: appIcon
                anchors.centerIn: parent
                width: 30
                height: 30
                implicitSize: 30
                asynchronous: true
                source: (!parent.hasThumb && root.itemData && root.itemData.iconSource) ? root.itemData.iconSource : ""
                visible: !parent.hasThumb && source.toString().length > 0 && status === Image.Ready
            }

            Icon {
                anchors.centerIn: parent
                visible: !parent.hasThumb && !appIcon.visible
                icon: root.confirming
                    ? "warning"
                    : ((root.itemData && root.itemData.fallbackIcon) ? root.itemData.fallbackIcon : "apps")
                size: 19
                animateColor: root.animateIcon
                filled: root.selected || root.confirming
                color: {
                    root.animateIcon;   // Also ends a fade still running when new data arrives
                    return (root.selected || root.confirming) ? root.effectiveAccent : Theme.textOnSurfaceVariant;
                }
            }
        }

        // Title + Subtitle
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1

            Text {
                Layout.fillWidth: true
                text: (root.itemData && root.itemData.title) ? root.itemData.title : ""
                textFormat: Text.PlainText
                color: root.confirming ? Theme.error : Theme.textOnSurface
                font.family: (root.itemData && root.itemData.monoTitle) ? Constants.fontMono : Constants.fontSans
                font.pixelSize: (root.itemData && root.itemData.monoTitle) ? (Constants.fontSizeMd + 1) : Constants.fontSizeMd
                font.weight: (root.selected || (root.itemData && root.itemData.monoTitle)) ? Font.DemiBold : Font.Medium
                font.features: (root.itemData && root.itemData.monoTitle) ? ({ "tnum": 1 }) : ({})
                elide: Text.ElideRight
            }

            Text {
                visible: text.length > 0
                Layout.fillWidth: true
                text: root.confirming
                    ? "Press Enter again to confirm"
                    : ((root.itemData && root.itemData.subtitle) ? root.itemData.subtitle : "")
                textFormat: Text.PlainText
                color: root.confirming
                    ? Theme.error
                    : (root.selected
                        ? Theme.alpha(Theme.textOnSurface, 0.78)
                        : Theme.alpha(Theme.textOnSurfaceVariant, 0.78))
                font.family: Constants.fontSans
                font.pixelSize: Constants.fontSizeXs
                font.weight: root.confirming ? Font.DemiBold : Font.Normal
                elide: Text.ElideRight
            }
        }

        // Optional status / category / action badge
        Rectangle {
            visible: root.effectiveBadge.length > 0
            implicitWidth: badgeLbl.implicitWidth + 12
            implicitHeight: 20
            radius: 10
            color: root.confirming
                ? Theme.alpha(Theme.error, Theme.isLight ? 0.22 : 0.28)
                : Theme.glassControlFill

            Text {
                id: badgeLbl
                anchors.centerIn: parent
                text: root.effectiveBadge
                color: root.confirming ? Theme.error : Theme.textOnSurfaceVariant
                font.family: Constants.fontMono
                font.pixelSize: Constants.fontSizeXs - 2
                font.weight: root.confirming ? Font.DemiBold : Font.Medium
            }
        }

        // Inline delete button for clipboard rows
        Loader {
            active: Boolean(root.itemData && root.itemData.kind === "clipboard")
            visible: active && (root.selected || (root.allowHover && rowHover.hovered))
            z: 2
            sourceComponent: deleteButton
        }

        // Active row Return keycap hint
        Rectangle {
            visible: root.selected
            implicitWidth: 24
            implicitHeight: 22
            radius: 7
            color: Theme.alpha(root.effectiveAccent, Theme.isLight ? 0.22 : 0.28)

            Icon {
                anchors.centerIn: parent
                icon: "keyboard_return"
                size: 14
                color: root.effectiveAccent
            }
        }
    }

    Component {
        id: deleteButton

        Item {
            implicitWidth: 24
            implicitHeight: 24

            Rectangle {
                anchors.fill: parent
                radius: 7
                color: delMouse.containsMouse
                    ? Theme.alpha(Theme.error, Theme.isLight ? 0.22 : 0.28)
                    : Theme.glassControlFill
            }

            Icon {
                anchors.centerIn: parent
                icon: "delete_outline"
                size: 14
                color: delMouse.containsMouse ? Theme.error : Theme.textOnSurfaceVariant
            }

            MouseArea {
                id: delMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPositionChanged: root.hovered()
                onClicked: (mouse) => {
                    mouse.accepted = true;
                    root.deleted();
                }
            }
        }
    }

    Component {
        id: thumbComponent

        ClippingRectangle {
            radius: 8
            color: Theme.glassControlFill

            Image {
                anchors.fill: parent
                source: root.itemData.thumbSource
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: !(root.itemData && root.itemData.thumbNoCache)
                smooth: true
                sourceSize.width: 112
                sourceSize.height: 72
            }
        }
    }
}
