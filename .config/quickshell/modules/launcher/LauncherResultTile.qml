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

    readonly property color effectiveAccent: confirming ? Theme.error : accentColor
    readonly property color secondaryAccent: Theme.mixColor(effectiveAccent, Theme.tertiary, 0.45)
    readonly property bool isThumbTile: Boolean(itemData && itemData.thumbSource)
    readonly property bool isEmojiTile: Boolean(itemData && itemData.emoji)
    readonly property string effectiveBadge: confirming
        ? "Confirm?"
        : ((itemData && itemData.badgeText) ? itemData.badgeText : "")

    Item {
        anchors.fill: parent
        anchors.margins: root.isThumbTile ? 5 : 4

        scale: (root.isThumbTile && tileMouse.pressed) ? 0.98 : 1.0
        Behavior on scale {
            NumberAnimation { duration: 100; easing.type: Easing.OutCubic }
        }

        // === Standard App / Command Tile ===
        // Selected state: smooth mode-accented vertical gradient (native Rectangle, no FBO)
        Rectangle {
            anchors.fill: parent
            radius: 14
            visible: !root.isThumbTile && root.selected
            gradient: Gradient {
                orientation: Gradient.Vertical
                GradientStop { position: 0.0; color: Theme.alpha(root.effectiveAccent, Theme.isLight ? 0.24 : 0.28) }
                GradientStop { position: 1.0; color: Theme.alpha(root.secondaryAccent, Theme.isLight ? 0.14 : 0.18) }
            }
        }

        // Hover state when not selected
        Rectangle {
            anchors.fill: parent
            radius: 14
            visible: !root.isThumbTile && !root.selected && root.allowHover && tileMouse.containsMouse
            color: Theme.glassWellHover
        }

        // Only the layout this kind of item needs is built
        Loader {
            anchors.fill: parent
            sourceComponent: root.isThumbTile ? wallpaperTile : (root.isEmojiTile ? emojiTile : standardTile)
        }

        MouseArea {
            id: tileMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPositionChanged: root.hovered()
            onClicked: (mouse) => {
                const shift = (mouse.modifiers & Qt.ShiftModifier) !== 0;
                root.activated(shift);
            }
        }
    }

    // === Full-Bleed Wallpaper Gallery Tile (matching HomeWallpaperView) ===
    Component {
        id: wallpaperTile

        ClippingRectangle {
            anchors.fill: parent
            radius: Constants.radiusMd
            color: Theme.glassControlFill
            contentUnderBorder: true
            border.width: root.selected
                ? 2
                : ((root.itemData && root.itemData.isCurrent)
                    ? 2
                    : (root.allowHover && tileMouse.containsMouse ? 1 : 0))
            border.color: root.selected
                ? root.effectiveAccent
                : ((root.itemData && root.itemData.isCurrent)
                    ? Theme.primary
                    : Theme.alpha("#ffffff", 0.35))

            Image {
                anchors.fill: parent
                source: root.itemData.thumbSource
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: true
                smooth: true
                sourceSize.width: 360
                sourceSize.height: 220
            }

            // Subtle bottom scrim for readable filename
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 42
                gradient: Gradient {
                    orientation: Gradient.Vertical
                    GradientStop { position: 0.0; color: "transparent" }
                    GradientStop { position: 1.0; color: Theme.alpha("#000000", 0.72) }
                }
            }

            Text {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 8
                text: (root.itemData && root.itemData.title) ? root.itemData.title : ""
                textFormat: Text.PlainText
                color: "#ffffff"
                font.family: Constants.fontSans
                font.pixelSize: Constants.fontSizeXs
                font.weight: (root.selected || (root.itemData && root.itemData.isCurrent)) ? Font.DemiBold : Font.Medium
                elide: Text.ElideRight
            }

            // Active circular check badge (identical to HomeWallpaperView)
            Rectangle {
                visible: Boolean(root.itemData && root.itemData.isCurrent)
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.margins: 8
                width: 24
                height: 24
                radius: 12
                color: Theme.primary

                Icon {
                    anchors.centerIn: parent
                    icon: "check"
                    size: 15
                    weight: 600
                    color: Theme.textOnPrimary
                }
            }
        }
    }

    // === Compact Emoji Tile (glyph + :shortcode: subtitle, up to 2 clean lines) ===
    Component {
        id: emojiTile

        ColumnLayout {
            anchors.fill: parent
            anchors.topMargin: 7
            anchors.bottomMargin: 5
            anchors.leftMargin: 5
            anchors.rightMargin: 5
            spacing: 2

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: root.itemData.emoji
                font.family: "Noto Color Emoji"
                font.pixelSize: 25
            }

            Text {
                Layout.fillWidth: true
                Layout.fillHeight: true
                text: root.itemData.shortcode
                    ? root.itemData.shortcode.replace(/_/g, "_\u200b")
                    : ""
                color: root.selected
                    ? Theme.textOnSurface
                    : Theme.alpha(Theme.textOnSurfaceVariant, 0.78)
                font.family: Constants.fontMono
                font.pixelSize: Constants.fontSizeXs - 2
                font.weight: root.selected ? Font.Medium : Font.Normal
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignTop
                wrapMode: Text.Wrap
                maximumLineCount: 2
                lineHeight: 1.05
                elide: Text.ElideRight
            }
        }
    }

    // Standard app / command tile: icon, title, terminal dot and state pill
    Component {
        id: standardTile

        Item {
            // Subtle top accent bar on selected tile
            Rectangle {
                visible: root.selected
                anchors.top: parent.top
                anchors.topMargin: 5
                anchors.horizontalCenter: parent.horizontalCenter
                width: 24
                height: 2.5
                radius: 1.25
                color: root.effectiveAccent
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.topMargin: 12
                anchors.bottomMargin: 8
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                spacing: 7

                // Centered 42x42 icon slot
                Item {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 42
                    Layout.preferredHeight: 42

                    Rectangle {
                        anchors.fill: parent
                        radius: 11
                        color: (root.selected || root.confirming)
                            ? Theme.alpha(root.effectiveAccent, Theme.isLight ? 0.18 : 0.22)
                            : Theme.glassControlFill
                        visible: !appIcon.visible
                    }

                    IconImage {
                        id: appIcon
                        anchors.centerIn: parent
                        width: 38
                        height: 38
                        implicitSize: 38
                        asynchronous: true
                        source: (root.itemData && root.itemData.iconSource) ? root.itemData.iconSource : ""
                        visible: source.toString().length > 0 && status === Image.Ready
                    }

                    Icon {
                        anchors.centerIn: parent
                        visible: !appIcon.visible
                        icon: root.confirming
                            ? "warning"
                            : ((root.itemData && root.itemData.fallbackIcon) ? root.itemData.fallbackIcon : "apps")
                        size: 23
                        animateColor: root.animateIcon
                        filled: root.selected || root.confirming
                        color: {
                            root.animateIcon;   // Also ends a fade still running when new data arrives
                            return (root.selected || root.confirming) ? root.effectiveAccent : Theme.textOnSurfaceVariant;
                        }
                    }
                }

                // Centered title (up to 2 lines)
                Text {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    text: root.confirming
                        ? "Confirm?"
                        : ((root.itemData && root.itemData.title) ? root.itemData.title : "")
                    textFormat: Text.PlainText
                    color: root.confirming ? Theme.error : Theme.textOnSurface
                    font.family: (root.itemData && root.itemData.monoTitle) ? Constants.fontMono : Constants.fontSans
                    font.pixelSize: Constants.fontSizeXs
                    font.weight: (root.selected || root.confirming) ? Font.DemiBold : Font.Medium
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignTop
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
            }

            // Subtle terminal dot badge in top-right corner for terminal apps
            Icon {
                visible: Boolean(root.itemData && root.itemData.runInTerminal)
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.topMargin: 7
                anchors.rightMargin: 7
                icon: "terminal"
                size: 12
                color: Theme.alpha(Theme.textOnSurfaceVariant, 0.72)
            }

            // Compact state pill for command tiles (e.g. On / Off / Dark / Light / Active)
            Rectangle {
                visible: !root.confirming
                    && root.itemData
                    && root.itemData.kind === "command"
                    && root.effectiveBadge.length > 0
                    && root.effectiveBadge.length <= 6
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.topMargin: 6
                anchors.rightMargin: 6
                implicitWidth: stateBadgeLbl.implicitWidth + 8
                implicitHeight: 15
                radius: 7.5
                color: root.selected
                    ? Theme.alpha(root.effectiveAccent, Theme.isLight ? 0.22 : 0.28)
                    : Theme.glassControlFill

                Text {
                    id: stateBadgeLbl
                    anchors.centerIn: parent
                    text: root.effectiveBadge
                    color: root.selected ? root.effectiveAccent : Theme.textOnSurfaceVariant
                    font.family: Constants.fontMono
                    font.pixelSize: Constants.fontSizeXs - 3
                    font.weight: Font.Medium
                }
            }
        }
    }
}
