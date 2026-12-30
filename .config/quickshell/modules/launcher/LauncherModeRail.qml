import QtQuick
import QtQuick.Layouts
import "../../config"
import "../../services"

Item {
    id: root

    property string mode: "apps"
    property bool focused: false
    property bool allowHover: true
    signal modeSelected(string modeId)

    implicitHeight: 32

    Item {
        id: tabsRow
        anchors.fill: parent

        Repeater {
            model: LauncherService.modes

            delegate: Item {
                id: seg
                required property var modelData
                required property int index

                readonly property bool isActive: root.mode === modelData.id
                readonly property bool isFocusedActive: isActive && root.focused
                readonly property bool isHovered: root.allowHover && segMouse.containsMouse
                readonly property color segColor: LauncherService.modeColor(modelData.id)
                readonly property int segX: Math.round(index * tabsRow.width / LauncherService.modes.length)
                readonly property int segNextX: Math.round((index + 1) * tabsRow.width / LauncherService.modes.length)

                x: segX
                y: 0
                width: Math.max(1, segNextX - segX)
                height: tabsRow.height

                // Soft upward glass light-bleed rising from the active/hovered segment line
                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: lineSeg.top
                    height: 24
                    opacity: seg.isFocusedActive
                        ? 1.0
                        : (seg.isActive ? 0.50 : (seg.isHovered ? 0.40 : 0.0))

                    Behavior on opacity {
                        NumberAnimation { duration: 95; easing.type: Easing.OutCubic }
                    }

                    gradient: Gradient {
                        orientation: Gradient.Vertical
                        GradientStop { position: 0.0; color: "transparent" }
                        GradientStop { position: 1.0; color: Theme.alpha(seg.segColor, Theme.isLight ? 0.22 : 0.26) }
                    }
                }

                // Borderless minimal mode label + prefix
                Row {
                    id: labelRow
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: -1
                    spacing: 4

                    Text {
                        visible: seg.modelData.prefix.trim().length > 0
                        text: seg.modelData.prefix.trim()
                        color: seg.segColor
                        opacity: seg.isActive ? 1.0 : (seg.isHovered ? 0.85 : 0.46)
                        font.family: Constants.fontMono
                        font.pixelSize: Constants.fontSizeXs - 1
                        font.weight: Font.Bold

                        Behavior on opacity {
                            NumberAnimation { duration: 90; easing.type: Easing.OutCubic }
                        }
                    }

                    Text {
                        text: seg.modelData.label
                        color: seg.isFocusedActive
                            ? Theme.textOnSurface
                            : (seg.isActive
                                ? Theme.alpha(Theme.textOnSurface, 0.90)
                                : (seg.isHovered
                                    ? Theme.alpha(Theme.textOnSurface, 0.85)
                                    : Theme.alpha(Theme.textOnSurfaceVariant, 0.56)))
                        font.family: Constants.fontSans
                        font.pixelSize: Constants.fontSizeXs
                        font.weight: seg.isActive ? Font.DemiBold : Font.Medium

                        Behavior on color {
                            ColorAnimation { duration: 90 }
                        }
                    }
                }

                // Pixel-aligned, single-layer continuous matugen spectrum line (zero overlapping seams)
                Rectangle {
                    id: lineSeg
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 2
                    color: seg.segColor
                    opacity: seg.isActive
                        ? 1.0
                        : (seg.isHovered
                            ? (Theme.isLight ? 0.56 : 0.52)
                            : (Theme.isLight ? 0.24 : 0.22))

                    Behavior on opacity {
                        NumberAnimation { duration: 95; easing.type: Easing.OutCubic }
                    }
                }

                MouseArea {
                    id: segMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.modeSelected(seg.modelData.id)
                }
            }
        }
    }
}
