import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../../config"
import "../../components"
import "../../services"

PanelWindow {
    id: root

    // Sample interactive toggle states for visual testing
    property bool mockWifi: true
    property bool mockNightLight: false
    property bool mockCaffeine: false
    property bool mockDnd: false
    property real mockVolume: 0.68

    color: "transparent"
    implicitWidth: 780
    implicitHeight: 750

    WlrLayershell.namespace: Constants.glassNamespacePrefix + "playground"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    Component.onCompleted: WallpaperService.refresh()

    function cycleWallpaper(): void {
        if (!ThemeService.busy) WallpaperService.cycle(1);
    }

    Item {
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: HostConfig.playgroundVisible = false

        GlassSurface {
            anchors.fill: parent
            radius: HostConfig.glassCornerRadius
            shadowSpread: 14
            elevated: true

            Behavior on radius {
                NumberAnimation { duration: Constants.animNormal; easing.type: Easing.OutCubic }
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 22
                spacing: 14

                // Header
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Constants.spaceMd

                    Icon {
                        icon: "water_drop"
                        size: 24
                        filled: true
                        weight: 500
                        color: Theme.primary
                        Layout.alignment: Qt.AlignVCenter
                    }

                    ColumnLayout {
                        spacing: 2
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0

                        Text {
                            text: "Liquid Glass Studio"
                            color: Theme.textOnSurface
                            font.family: Constants.fontSans
                            font.pixelSize: Constants.fontSizeLg
                            font.weight: Font.DemiBold
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }

                        Text {
                            text: "Mode: " + HostConfig.appearanceMode + " · Preset: " + HostConfig.activePreset + " · Effective tint: " + Math.round(Theme.glassTintAlphaEffective * 100) + "%"
                            color: Theme.textOnSurfaceVariant
                            font.family: Constants.fontSans
                            font.pixelSize: Constants.fontSizeXs
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }
                    }

                    GlassButton {
                        icon: "close"
                        iconOnly: true
                        glassStyle: true
                        implicitWidth: 38
                        implicitHeight: 38
                        Layout.alignment: Qt.AlignTop | Qt.AlignRight
                        onClicked: HostConfig.playgroundVisible = false
                    }
                }

                // 1-Click Appearance Mode + Optical Preset Strip
                GlassCard {
                    variant: "well"
                    Layout.fillWidth: true
                    padding: 10

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        // Light / Dark mode selector
                        Repeater {
                            model: [
                                { id: "light", label: "Light", icon: "light_mode" },
                                { id: "dark",  label: "Dark",  icon: "dark_mode" }
                            ]

                            delegate: GlassButton {
                                required property var modelData
                                label: modelData.label
                                icon: modelData.icon
                                iconSize: 15
                                active: HostConfig.appearanceMode === modelData.id
                                horizontalPadding: 10
                                verticalPadding: 6
                                onClicked: HostConfig.setAppearance(modelData.id)
                            }
                        }

                        // Subtle mode/preset divider
                        Rectangle {
                            width: 1
                            Layout.preferredHeight: 22
                            color: Theme.alpha(Theme.textOnSurface, 0.14)
                        }

                        // Optical presets
                        Repeater {
                            model: HostConfig.allPresets

                            delegate: GlassButton {
                                required property var modelData
                                label: modelData.name
                                active: HostConfig.activePreset === modelData.name
                                horizontalPadding: 11
                                verticalPadding: 6
                                onClicked: HostConfig.applyPreset(modelData.name)
                            }
                        }

                        Item { Layout.fillWidth: true }

                        GlassButton {
                            icon: "bookmark_add"
                            iconOnly: true
                            horizontalPadding: 9
                            verticalPadding: 6
                            onClicked: HostConfig.saveCustomPreset("Custom")
                        }
                    }
                }

                // 2-column borderless inner wells
                GridLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    columns: 2
                    rowSpacing: 14
                    columnSpacing: 14

                    // Well 1: Live Optical Shader Tuning
                    GlassCard {
                        variant: "well"
                        title: "Glass Optics (live → host.json)"
                        titleIcon: "tune"
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        GlassSlider {
                            Layout.fillWidth: true
                            label: "Glass Tint"
                            icon: "opacity"
                            from: 0.10
                            to: 0.65
                            stepSize: 0.01
                            value: HostConfig.glassTintAlpha
                            valueText: Math.round(HostConfig.glassTintAlpha * 100) + "% → " + Math.round(Theme.glassTintAlphaEffective * 100) + "%"
                            onMoved: (v) => { HostConfig.glassTintAlpha = v; HostConfig.markCustomModified(); }
                        }

                        GlassSlider {
                            Layout.fillWidth: true
                            label: "Specular Rim"
                            icon: "flare"
                            from: 0.10
                            to: 1.40
                            stepSize: 0.02
                            value: HostConfig.glassSpecular
                            valueText: Math.round(HostConfig.glassSpecular * 100) + "%"
                            onMoved: (v) => { HostConfig.glassSpecular = v; HostConfig.markCustomModified(); }
                        }

                        GlassSlider {
                            Layout.fillWidth: true
                            label: "Rim Hairline"
                            icon: "line_weight"
                            from: 0.40
                            to: 1.40
                            stepSize: 0.02
                            value: HostConfig.glassRimThickness
                            valueText: HostConfig.glassRimThickness.toFixed(2) + "x"
                            onMoved: (v) => { HostConfig.glassRimThickness = v; HostConfig.markCustomModified(); }
                        }

                        GlassSlider {
                            Layout.fillWidth: true
                            label: "Bevel Lens"
                            icon: "lens_blur"
                            from: 6.0
                            to: 32.0
                            stepSize: 1.0
                            value: HostConfig.glassBevelWidth
                            valueText: Math.round(HostConfig.glassBevelWidth) + "px"
                            onMoved: (v) => { HostConfig.glassBevelWidth = v; HostConfig.markCustomModified(); }
                        }

                        GlassSlider {
                            Layout.fillWidth: true
                            label: "Dispersion"
                            icon: "gradient"
                            from: 0.0
                            to: 1.0
                            stepSize: 0.02
                            value: HostConfig.glassDispersion
                            valueText: Math.round(HostConfig.glassDispersion * 100) + "%"
                            onMoved: (v) => { HostConfig.glassDispersion = v; HostConfig.markCustomModified(); }
                        }

                        GlassSlider {
                            Layout.fillWidth: true
                            label: "Pointer Glow"
                            icon: "ads_click"
                            from: 0.0
                            to: 1.2
                            stepSize: 0.02
                            value: HostConfig.glassPointerGlow
                            valueText: Math.round(HostConfig.glassPointerGlow * 100) + "%"
                            onMoved: (v) => { HostConfig.glassPointerGlow = v; HostConfig.markCustomModified(); }
                        }
                    }

                    // Well 2: Floating Glass Capsules & Tabular Readouts
                    GlassCard {
                        variant: "well"
                        title: "Controls & Readouts"
                        titleIcon: "dashboard"
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        GridLayout {
                            Layout.fillWidth: true
                            columns: 2
                            uniformCellWidths: true
                            rowSpacing: 10
                            columnSpacing: 10

                            GlassButton {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                label: "Wi-Fi"
                                icon: "wifi"
                                active: root.mockWifi
                                onClicked: root.mockWifi = !root.mockWifi
                            }

                            GlassButton {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                label: "Night Light"
                                icon: "bedtime"
                                active: root.mockNightLight
                                onClicked: root.mockNightLight = !root.mockNightLight
                            }

                            GlassButton {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                label: "Caffeine"
                                icon: "coffee"
                                active: root.mockCaffeine
                                onClicked: root.mockCaffeine = !root.mockCaffeine
                            }

                            GlassButton {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                label: "DND"
                                icon: "do_not_disturb_on"
                                active: root.mockDnd
                                onClicked: root.mockDnd = !root.mockDnd
                            }
                        }

                        GlassSlider {
                            Layout.fillWidth: true
                            label: "Volume"
                            icon: "volume_up"
                            from: 0
                            to: 1
                            stepSize: 0.02
                            value: root.mockVolume
                            valueText: Math.round(root.mockVolume * 100) + "%"
                            onMoved: (v) => root.mockVolume = v
                        }

                        GlassSlider {
                            Layout.fillWidth: true
                            label: "Corner Radius"
                            icon: "rounded_corner"
                            from: 16
                            to: 38
                            stepSize: 1
                            value: HostConfig.glassCornerRadius
                            valueText: HostConfig.glassCornerRadius + "px"
                            onMoved: (v) => HostConfig.glassCornerRadius = Math.round(v)
                        }

                        Item { Layout.fillHeight: true }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Constants.spaceMd

                            Text {
                                text: "CPU 24% · 48°C"
                                color: Theme.textOnSurface
                                font.family: Constants.fontMono
                                font.pixelSize: Constants.fontSizeXs
                            }
                            Text {
                                text: "GPU 31% · 52°C"
                                color: Theme.secondary
                                font.family: Constants.fontMono
                                font.pixelSize: Constants.fontSizeXs
                            }
                            Text {
                                text: "RAM 11.4G"
                                color: Theme.tertiary
                                font.family: Constants.fontMono
                                font.pixelSize: Constants.fontSizeXs
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Constants.spaceSm

                            GlassButton {
                                label: "Laptop"
                                icon: "laptop_mac"
                                active: HostConfig.laptopPreviewMode
                                horizontalPadding: 11
                                onClicked: HostConfig.laptopPreviewMode = !HostConfig.laptopPreviewMode
                            }

                            GlassButton {
                                label: HostConfig.visualizerStyle === "wave" ? "Wave" : "Bars"
                                icon: "graphic_eq"
                                active: HostConfig.visualizerStyle === "wave"
                                horizontalPadding: 11
                                onClicked: HostConfig.toggleVisualizerStyle()
                            }

                            Item { Layout.fillWidth: true }

                            GlassButton {
                                label: HostConfig.mediaBadgeMode
                                icon: "album"
                                horizontalPadding: 11
                                onClicked: HostConfig.cycleMediaBadgeMode()
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Constants.spaceSm

                            GlassButton {
                                label: "Reset"
                                icon: "restart_alt"
                                horizontalPadding: 11
                                onClicked: HostConfig.resetGlassDefaults()
                            }

                            GlassButton {
                                readonly property var fontChoices: ["Adwaita Sans", "Noto Sans", "Adwaita Mono", "JetBrains Mono"]
                                label: HostConfig.barFont
                                icon: "text_fields"
                                horizontalPadding: 11
                                onClicked: {
                                    const idx = fontChoices.indexOf(HostConfig.barFont);
                                    const next = fontChoices[(idx + 1) % fontChoices.length];
                                    HostConfig.setBarFont(next);
                                }
                            }

                            Item { Layout.fillWidth: true }

                            GlassButton {
                                label: HostConfig.barMode === "centered" ? "Centered" : "Islands"
                                icon: "view_week"
                                active: HostConfig.barMode === "islands"
                                horizontalPadding: 11
                                onClicked: HostConfig.toggleBarMode()
                            }
                        }
                    }

                    // Bottom bar: live matugen scheme / seed colors / contrast & wallpaper switcher
                    GlassCard {
                        variant: "well"
                        Layout.columnSpan: 2
                        Layout.fillWidth: true
                        padding: 12

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12

                            // Output M3 accent swatches
                            RowLayout {
                                spacing: 7

                                Repeater {
                                    model: [
                                        { name: "Primary", col: Theme.primary },
                                        { name: "Secondary", col: Theme.secondary },
                                        { name: "Tertiary", col: Theme.tertiary },
                                        { name: "Error", col: Theme.error }
                                    ]

                                    delegate: Rectangle {
                                        required property var modelData
                                        width: 20
                                        height: 20
                                        radius: 10
                                        color: modelData.col
                                    }
                                }
                            }

                            Text {
                                text: Theme.wallpaper.length > 0
                                    ? Theme.wallpaper.split("/").pop()
                                    : "Fallback palette"
                                color: Theme.textOnSurfaceVariant
                                font.family: Constants.fontMono
                                font.pixelSize: Constants.fontSizeXs
                                elide: Text.ElideMiddle
                                Layout.fillWidth: true
                            }

                            GlassButton {
                                label: ThemeService.busy
                                    ? "Applying..."
                                    : ("Cycle Wallpaper (" + WallpaperService.wallpapers.length + ")")
                                icon: "wallpaper"
                                active: !ThemeService.busy
                                onClicked: root.cycleWallpaper()
                            }
                        }

                        // Row 2: Live matugen experiment strip (seed swatches, scheme switcher, contrast)
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12

                            // Clickable wallpaper source-color seeds (0..N)
                            RowLayout {
                                spacing: 6

                                Text {
                                    text: "Seed"
                                    color: Theme.textOnSurfaceVariant
                                    font.family: Constants.fontSans
                                    font.pixelSize: Constants.fontSizeXs
                                    font.weight: Font.Medium
                                }

                                Repeater {
                                    model: ThemeService.sourceColors

                                    delegate: Rectangle {
                                        required property string modelData
                                        required property int index
                                        readonly property bool selected: HostConfig.matugenSourceIndex === index

                                        width: selected ? 24 : 20
                                        height: selected ? 24 : 20
                                        radius: width * 0.5
                                        color: modelData
                                        border.width: selected ? 2.5 : 1
                                        border.color: selected
                                            ? (Theme.isLight ? Theme.textOnSurface : "#ffffff")
                                            : Theme.alpha(Theme.textOnSurface, 0.22)

                                        Behavior on width { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                                        Behavior on height { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: ThemeService.setSourceIndex(index)
                                        }
                                    }
                                }
                            }

                            // Scheme cycle button (left-click next, right-click previous)
                            GlassButton {
                                label: ThemeService.activeSchemeLabel
                                icon: "palette"
                                iconSize: 15
                                horizontalPadding: 11
                                verticalPadding: 6
                                onClicked: ThemeService.cycleScheme(1)
                                onRightClicked: ThemeService.cycleScheme(-1)
                            }

                            // Live contrast slider (-1.0 .. 1.0)
                            GlassSlider {
                                Layout.fillWidth: true
                                label: "Contrast"
                                icon: "contrast"
                                from: -1.0
                                to: 1.0
                                stepSize: 0.1
                                value: HostConfig.matugenContrast
                                valueText: (HostConfig.matugenContrast > 0 ? "+" : "") + HostConfig.matugenContrast.toFixed(1)
                                onMoved: (v) => ThemeService.setContrast(v)
                            }
                        }
                    }
                }
            }
        }
    }
}
