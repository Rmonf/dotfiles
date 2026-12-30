import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import "../../config"
import "../../components"
import "../../services"

ColumnLayout {
    id: root

    property bool active: false

    spacing: Constants.spaceMd

    Timer {
        id: refreshTimer
        interval: 250
        repeat: false
        onTriggered: {
            if (root.active) WallpaperService.refresh();
        }
    }

    Component.onCompleted: {
        if (active) refreshTimer.restart();
    }

    onActiveChanged: {
        if (active) refreshTimer.restart();
        else refreshTimer.stop();
    }

    // Wallpaper Gallery card
    GlassCard {
        variant: "well"
        Layout.fillWidth: true
        Layout.fillHeight: true
        padding: Constants.spaceMd

        // Header row
        RowLayout {
            Layout.fillWidth: true
            spacing: Constants.spaceSm

            Icon {
                icon: "wallpaper"
                size: 17
                filled: true
                color: Theme.primary
            }

            Text {
                text: "Wallpapers"
                color: Theme.textOnSurface
                font.family: Constants.fontSans
                font.pixelSize: Constants.fontSizeSm
                font.weight: Font.DemiBold
            }

            Rectangle {
                visible: !WallpaperService.awwwRunning
                implicitWidth: awwwHintRow.implicitWidth + 14
                implicitHeight: 22
                radius: 11
                color: awwwStartMouse.containsMouse
                    ? Theme.alpha(Theme.primary, Theme.isLight ? 0.22 : 0.26)
                    : Theme.glassControlFill

                Behavior on color { ColorAnimation { duration: Constants.animFast } }

                Row {
                    id: awwwHintRow
                    anchors.centerIn: parent
                    spacing: 4

                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        icon: "play_arrow"
                        size: 13
                        color: Theme.primary
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Start awww-daemon"
                        color: Theme.textOnSurfaceVariant
                        font.family: Constants.fontSans
                        font.pixelSize: Constants.fontSizeXs - 1
                        font.weight: Font.Medium
                    }
                }

                MouseArea {
                    id: awwwStartMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: WallpaperService.startDaemon()
                }
            }

            Item { Layout.fillWidth: true }

            Text {
                visible: WallpaperService.busy
                text: "Applying…"
                color: Theme.primary
                font.family: Constants.fontSans
                font.pixelSize: Constants.fontSizeXs
                font.weight: Font.Medium
            }

            GlassButton {
                visible: WallpaperService.wallpapers.length > 1
                icon: "shuffle"
                iconOnly: true
                iconSize: 16
                implicitWidth: 32
                implicitHeight: 32
                onClicked: WallpaperService.shuffle()
            }

            GlassButton {
                icon: "refresh"
                iconOnly: true
                iconSize: 16
                implicitWidth: 32
                implicitHeight: 32
                onClicked: WallpaperService.refresh()
            }
        }

        // Empty state
        Text {
            visible: WallpaperService.wallpapers.length === 0
            text: "No wallpapers found in " + Constants.wallpaperDir
            color: Theme.textOnSurfaceVariant
            font.family: Constants.fontSans
            font.pixelSize: Constants.fontSizeSm
            Layout.fillWidth: true
        }

        // Scrollable 3-column virtualized async thumbnail grid with rounded GPU clipping
        ClippingRectangle {
            id: wpViewport
            visible: WallpaperService.wallpapers.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 150
            radius: Constants.radiusMd
            color: "transparent"

            GridView {
                id: wpGrid
                readonly property int cols: 3
                readonly property int tileGap: Constants.spaceMd
                readonly property int tileHeight: 132

                cellWidth: Math.max(80, Math.floor((wpViewport.width + tileGap) / cols))
                cellHeight: tileHeight + tileGap
                x: Math.max(0, Math.floor((wpViewport.width - (cellWidth * cols - tileGap)) * 0.5))
                y: 0
                width: cellWidth * cols
                height: wpViewport.height
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                keyNavigationEnabled: false
                cacheBuffer: tileHeight * 2
                model: WallpaperService.wallpapers

                delegate: Item {
                    id: wpTile
                    required property var modelData
                    readonly property bool isCurrent: modelData.path === WallpaperService.currentPath
                    readonly property bool isHovered: wpMouse.containsMouse

                    width: wpGrid.cellWidth
                    height: wpGrid.cellHeight

                    Item {
                        anchors.top: parent.top
                        anchors.left: parent.left
                        width: parent.width - wpGrid.tileGap
                        height: parent.height - wpGrid.tileGap

                        scale: wpMouse.pressed ? 0.98 : 1.0
                        Behavior on scale { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }

                        ClippingRectangle {
                            anchors.fill: parent
                            radius: Constants.radiusMd
                            color: Theme.glassControlFill
                            contentUnderBorder: true
                            border.width: wpTile.isCurrent ? 2 : (wpTile.isHovered ? 1 : 0)
                            border.color: wpTile.isCurrent ? Theme.primary : Theme.alpha("#ffffff", 0.35)

                            Image {
                                anchors.fill: parent
                                source: wpTile.modelData.fileUrl
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                cache: true
                                smooth: true
                                mipmap: true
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
                                    GradientStop { position: 0.0; color: "transparent" }
                                    GradientStop { position: 1.0; color: Theme.alpha("#000000", 0.72) }
                                }
                            }

                            Text {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.margins: 8
                                text: wpTile.modelData.name
                                textFormat: Text.PlainText
                                color: "#ffffff"
                                font.family: Constants.fontSans
                                font.pixelSize: Constants.fontSizeXs
                                font.weight: wpTile.isCurrent ? Font.DemiBold : Font.Medium
                                elide: Text.ElideRight
                            }

                            // Active indicator badge
                            Rectangle {
                                visible: wpTile.isCurrent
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

                        MouseArea {
                            id: wpMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: WallpaperService.apply(wpTile.modelData.path)
                        }
                    }
                }
            }
        }

        // Compact awww transition selector + duration pill
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Icon {
                icon: "animation"
                size: 15
                filled: true
                color: Theme.primary
            }

            Flow {
                Layout.fillWidth: true
                spacing: 5

                Repeater {
                    model: WallpaperService.transitions

                    delegate: GlassButton {
                        required property var modelData
                        label: modelData.label
                        active: HostConfig.wallpaperTransition === modelData.id
                        horizontalPadding: 9
                        verticalPadding: 3
                        implicitHeight: 26
                        onClicked: HostConfig.setWallpaperTransition(modelData.id)
                    }
                }
            }

            // Duration pill (click cycles presets; scroll fine-tunes +/- 0.2s)
            Rectangle {
                visible: HostConfig.wallpaperTransition !== "none"
                implicitWidth: durLbl.implicitWidth + 16
                implicitHeight: 26
                radius: 13
                color: durMouse.containsMouse ? Theme.glassControlHover : Theme.glassControlFill

                Behavior on color { ColorAnimation { duration: Constants.animFast } }

                Text {
                    id: durLbl
                    anchors.centerIn: parent
                    text: Number(HostConfig.wallpaperTransitionDuration).toFixed(1) + "s"
                    color: Theme.textOnSurface
                    font.family: Constants.fontMono
                    font.pixelSize: Constants.fontSizeXs - 1
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                }

                MouseArea {
                    id: durMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const steps = [0.6, 1.0, 1.2, 1.6, 2.0];
                        const cur = HostConfig.wallpaperTransitionDuration;
                        let next = steps[0];
                        for (let i = 0; i < steps.length; i++) {
                            if (steps[i] > cur + 0.05) {
                                next = steps[i];
                                break;
                            }
                        }
                        HostConfig.setWallpaperTransitionDuration(next);
                    }
                    WheelStepper { id: durWheel }
                    onWheel: (wheel) => {
                        const n = durWheel.steps(wheel);
                        if (n !== 0) HostConfig.setWallpaperTransitionDuration(HostConfig.wallpaperTransitionDuration + n * 0.2);
                        wheel.accepted = true;
                    }
                }
            }
        }
    }

    // Live Matugen Palette & Appearance controls
    GlassCard {
        variant: "well"
        title: "Theme & Matugen Palette"
        titleIcon: "palette"
        Layout.fillWidth: true
        padding: Constants.spaceMd

        // Appearance mode + Extracted seed color swatches
        RowLayout {
            Layout.fillWidth: true
            spacing: Constants.spaceSm

            Repeater {
                model: [
                    { id: "dark",  label: "Dark",  icon: "dark_mode" },
                    { id: "light", label: "Light", icon: "light_mode" }
                ]

                delegate: GlassButton {
                    required property var modelData
                    label: modelData.label
                    icon: modelData.icon
                    iconSize: 15
                    active: HostConfig.appearanceMode === modelData.id
                    horizontalPadding: 11
                    verticalPadding: 6
                    implicitHeight: 32
                    onClicked: HostConfig.setAppearance(modelData.id)
                }
            }

            Item { Layout.fillWidth: true }

            // Extracted wallpaper seed swatches
            Row {
                visible: ThemeService.sourceColors.length > 0
                spacing: 6

                Repeater {
                    model: ThemeService.sourceColors

                    delegate: Rectangle {
                        required property int index
                        required property string modelData
                        readonly property bool selected: HostConfig.matugenSourceIndex === index

                        width: 22
                        height: 22
                        radius: 11
                        color: modelData
                        border.width: selected ? 2.5 : 1
                        border.color: selected
                            ? (Theme.isLight ? "#0d1220" : "#ffffff")
                            : Theme.alpha("#ffffff", 0.30)

                        scale: swatchMouse.pressed ? 0.90 : (swatchMouse.containsMouse ? 1.12 : 1.0)
                        Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

                        MouseArea {
                            id: swatchMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: ThemeService.setSourceIndex(index)
                        }
                    }
                }
            }
        }

        // Scheme selector chips
        Flow {
            Layout.fillWidth: true
            spacing: 6

            Repeater {
                model: ThemeService.schemes

                delegate: GlassButton {
                    required property var modelData
                    label: modelData.label
                    active: HostConfig.matugenScheme === modelData.id
                    horizontalPadding: 10
                    verticalPadding: 4
                    implicitHeight: 28
                    onClicked: ThemeService.setScheme(modelData.id)
                }
            }
        }

        // Live matugen contrast slider
        GlassSlider {
            Layout.fillWidth: true
            icon: "contrast"
            label: "Palette Contrast"
            valueText: Number(HostConfig.matugenContrast).toFixed(1)
            from: -1.0
            to: 1.0
            stepSize: 0.1
            value: HostConfig.matugenContrast
            onMoved: (v) => ThemeService.setContrast(v)
        }
    }
}
