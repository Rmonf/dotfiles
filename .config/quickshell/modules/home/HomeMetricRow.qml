import QtQuick
import QtQuick.Layouts
import "../../config"
import "../../components"

ColumnLayout {
    id: root

    property string icon: ""
    property string label: ""
    property int percent: 0
    property string badge: ""
    property string detail: ""

    readonly property color barStart: percent >= 88
        ? Theme.error
        : (percent >= 72 ? "#f59e0b" : Theme.primary)

    readonly property color barEnd: percent >= 88
        ? "#ff4d6d"
        : (percent >= 72 ? "#fbbf24" : Theme.tertiary)

    Layout.fillWidth: true
    spacing: 5

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Icon {
            icon: root.icon
            size: 16
            filled: true
            color: root.barStart
        }

        Text {
            text: root.label
            textFormat: Text.PlainText
            color: Theme.textOnSurface
            font.family: Constants.fontSans
            font.pixelSize: Constants.fontSizeSm - 1
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }

        Rectangle {
            visible: root.badge.length > 0
            implicitWidth: badgeLbl.implicitWidth + 10
            implicitHeight: 19
            radius: 9.5
            color: Theme.glassControlFill

            Text {
                id: badgeLbl
                anchors.centerIn: parent
                text: root.badge
                color: Theme.textOnSurfaceVariant
                font.family: Constants.fontMono
                font.pixelSize: Constants.fontSizeXs - 1
                font.weight: Font.Medium
                font.features: ({ "tnum": 1 })
            }
        }

        Item { Layout.fillWidth: true }

        Text {
            visible: root.detail.length > 0
            text: root.detail
            color: Theme.textOnSurfaceVariant
            font.family: Constants.fontMono
            font.pixelSize: Constants.fontSizeXs
            font.features: ({ "tnum": 1 })
        }

        Text {
            text: root.percent + "%"
            color: Theme.textOnSurface
            font.family: Constants.fontMono
            font.pixelSize: Constants.fontSizeXs
            font.weight: Font.DemiBold
            font.features: ({ "tnum": 1 })
            Layout.preferredWidth: 34
            horizontalAlignment: Text.AlignRight
        }
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 7
        radius: 3.5
        color: Theme.sliderTrackFill

        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: Math.max(parent.implicitHeight, Math.round((Math.max(0, Math.min(100, root.percent)) / 100.0) * parent.width))
            radius: parent.radius

            Behavior on width {
                NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
            }

            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: Theme.alpha(root.barStart, 0.90) }
                GradientStop { position: 1.0; color: Theme.alpha(root.barEnd, 0.96) }
            }
        }
    }
}
