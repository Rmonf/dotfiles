import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import "../../config"
import "../../components"
import "../../services"

ColumnLayout {
    id: root

    property bool panelActive: true

    signal openSectionRequested(string sectionId)

    spacing: Constants.spaceMd

    readonly property string appearanceLabel: Theme.isLight ? "Light" : "Dark"
    readonly property string appearanceIcon: Theme.isLight ? "light_mode" : "dark_mode"

    readonly property string wallpaperUrl: Theme.wallpaper && Theme.wallpaper.length > 0
        ? WallpaperService.fileUrl(Theme.wallpaper)
        : ""

    readonly property var quickTiles: [
        {
            id: "network",
            icon: NetworkService.networkIcon,
            label: "Network",
            sublabel: NetworkService.activeLabel,
            active: NetworkService.connected,
            expandable: true,
            enabled: true,
            gradStart: Theme.primary,
            gradEnd: Theme.tertiary
        },
        {
            id: "nightlight",
            icon: NightLightService.enabled ? "bedtime" : "wb_twilight",
            label: "Night Light",
            sublabel: !NightLightService.available
                ? "Unavailable"
                : (NightLightService.enabled ? (NightLightService.temperature + "K") : "Off"),
            active: NightLightService.enabled,
            expandable: false,
            enabled: NightLightService.available,
            gradStart: "#f59e0b",
            gradEnd: "#fbbf24"
        },
        {
            id: "caffeine",
            icon: CaffeineService.icon,
            label: "Caffeine",
            sublabel: CaffeineService.statusText,
            active: CaffeineService.active,
            expandable: false,
            enabled: true,
            gradStart: Theme.primary,
            gradEnd: Theme.tertiary
        },
        {
            id: "dnd",
            icon: NotificationStore.dnd ? "do_not_disturb_on" : "notifications",
            label: "Do Not Disturb",
            sublabel: NotificationStore.dnd ? "On" : "Off",
            active: NotificationStore.dnd,
            expandable: false,
            enabled: true,
            gradStart: Theme.primary,
            gradEnd: Theme.tertiary
        },
        {
            id: "appearance",
            icon: root.appearanceIcon,
            label: "Appearance",
            sublabel: root.appearanceLabel,
            active: HostConfig.appearanceMode === "light",
            expandable: false,
            enabled: true,
            gradStart: Theme.primary,
            gradEnd: Theme.tertiary
        },
        {
            id: "wallpaper",
            icon: "wallpaper",
            label: "Wallpaper",
            sublabel: ThemeService.activeSchemeLabel,
            active: false,
            expandable: true,
            enabled: true,
            gradStart: Theme.primary,
            gradEnd: Theme.tertiary
        }
    ]

    function triggerTile(tileId: string): void {
        if (tileId === "network") root.openSectionRequested("wifi");
        else if (tileId === "nightlight") NightLightService.toggle();
        else if (tileId === "caffeine") CaffeineService.toggle();
        else if (tileId === "dnd") NotificationStore.toggleDnd();
        else if (tileId === "appearance") HostConfig.cycleAppearance();
        else if (tileId === "wallpaper") root.openSectionRequested("wallpaper");
    }

    // 1. Wallpaper Hero Profile Toast (User, user@host, Uptime, Hyprland version, Arch kernel)
    ClippingRectangle {
        id: profileToast
        Layout.fillWidth: true
        implicitHeight: 128
        radius: 20
        color: Theme.glassWellFill

        readonly property real naturalAspect: (bannerImg.implicitWidth > 0 && bannerImg.implicitHeight > 0)
            ? (bannerImg.implicitHeight / bannerImg.implicitWidth)
            : (9.0 / 16.0)
        readonly property real renderedImgHeight: Math.max(height, width * naturalAspect)
        readonly property real maxScrollY: Math.max(0, renderedImgHeight - height)

        // Only animate vertical crop during active wheel scrolling (instant snap on open/resize)
        property bool _wheelScrolling: false

        Timer {
            id: wheelAnimTimer
            interval: 200
            repeat: false
            onTriggered: profileToast._wheelScrolling = false
        }

        // Live current wallpaper (decoded asynchronously off the UI thread; stays alive while HomePanel is open)
        Image {
            id: bannerImg
            x: 0
            width: profileToast.width
            height: profileToast.renderedImgHeight
            y: -Math.round(HostConfig.homeBannerOffset * profileToast.maxScrollY)
            source: root.wallpaperUrl
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
            smooth: true
            sourceSize.width: 1000
            opacity: status === Image.Ready ? 1.0 : 0.0

            Behavior on opacity {
                NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
            }

            Behavior on y {
                enabled: profileToast._wheelScrolling
                NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
            }
        }

        readonly property color scrimBase: Theme.isLight
            ? Theme.mixColor(Theme.surfaceBright, "#ffffff", 0.65)
            : Qt.rgba(0.03, 0.04, 0.07, 1.0)
        readonly property color bannerInk: Theme.isLight ? "#0f1422" : "#ffffff"

        // Left-to-right gradiented shadow (subtle sheer light frost in light mode, dark shadow in dark mode)
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.00; color: Theme.alpha(profileToast.scrimBase, Theme.isLight ? 0.74 : 0.90) }
                GradientStop { position: 0.42; color: Theme.alpha(profileToast.scrimBase, Theme.isLight ? 0.50 : 0.68) }
                GradientStop { position: 0.72; color: Theme.alpha(profileToast.scrimBase, Theme.isLight ? 0.17 : 0.28) }
                GradientStop { position: 1.00; color: Theme.alpha(profileToast.scrimBase, Theme.isLight ? 0.00 : 0.04) }
            }
        }

        // Subtle specular sheen border
        Rectangle {
            anchors.fill: parent
            radius: profileToast.radius
            color: "transparent"
            border.width: 1
            border.color: Theme.isLight
                ? Theme.alpha("#ffffff", bannerMouse.containsMouse ? 0.42 : 0.24)
                : Theme.alpha("#ffffff", bannerMouse.containsMouse ? 0.24 : 0.12)
            Behavior on border.color { ColorAnimation { duration: Constants.animFast } }
        }

        // 5-line profile stack on the left
        ColumnLayout {
            anchors.left: parent.left
            anchors.leftMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width * 0.68
            spacing: 2

            // Line 1: User (bigger than the rest)
            Text {
                text: SystemStatsService.userName
                textFormat: Text.PlainText
                color: profileToast.bannerInk
                font.family: Constants.fontSans
                font.pixelSize: 22
                font.weight: Font.DemiBold
                font.letterSpacing: 0.3
                elide: Text.ElideRight
                Layout.fillWidth: true
            }

            // Line 2: user@host
            Text {
                text: SystemStatsService.hostName.length > 0
                    ? (SystemStatsService.userName + "@" + SystemStatsService.hostName)
                    : SystemStatsService.userName
                textFormat: Text.PlainText
                color: Theme.isLight ? Theme.primary : Theme.mixColor(Theme.primary, "#ffffff", 0.30)
                font.family: Constants.fontMono
                font.pixelSize: Constants.fontSizeXs
                font.weight: Font.DemiBold
                elide: Text.ElideRight
                Layout.fillWidth: true
                Layout.bottomMargin: 3
            }

            // Line 3: Uptime
            RowLayout {
                spacing: 6
                Icon { icon: "schedule"; size: 13; color: Theme.alpha(profileToast.bannerInk, 0.74) }
                Text {
                    text: "Uptime " + (SystemStatsService.uptimeText.length > 0 ? SystemStatsService.uptimeText : "—")
                    color: Theme.alpha(profileToast.bannerInk, 0.88)
                    font.family: Constants.fontMono
                    font.pixelSize: Constants.fontSizeXs - 1
                    font.features: ({ "tnum": 1 })
                }
            }

            // Line 4: Hyprland version
            RowLayout {
                spacing: 6
                Icon { icon: "layers"; size: 13; color: Theme.alpha(profileToast.bannerInk, 0.74) }
                Text {
                    text: "Hyprland " + (SystemStatsService.hyprlandVersion.length > 0 ? SystemStatsService.hyprlandVersion : "—")
                    textFormat: Text.PlainText
                    color: Theme.alpha(profileToast.bannerInk, 0.82)
                    font.family: Constants.fontMono
                    font.pixelSize: Constants.fontSizeXs - 1
                    font.features: ({ "tnum": 1 })
                }
            }

            // Line 5: Arch kernel version
            RowLayout {
                spacing: 6
                Icon { icon: "terminal"; size: 13; color: Theme.alpha(profileToast.bannerInk, 0.74) }
                Text {
                    text: "Arch " + (SystemStatsService.kernelVersion.length > 0 ? SystemStatsService.kernelVersion : "—")
                    textFormat: Text.PlainText
                    color: Theme.alpha(profileToast.bannerInk, 0.76)
                    font.family: Constants.fontMono
                    font.pixelSize: Constants.fontSizeXs - 1
                    font.features: ({ "tnum": 1 })
                }
            }
        }

        MouseArea {
            id: bannerMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.openSectionRequested("wallpaper")
            WheelStepper { id: bannerWheel }
            onWheel: (wheel) => {
                if (profileToast.maxScrollY <= 1) return;
                const n = bannerWheel.steps(wheel);
                if (n === 0) return;
                profileToast._wheelScrolling = true;
                wheelAnimTimer.restart();
                const step = 0.08;
                HostConfig.homeBannerOffset = Math.max(0.0, Math.min(1.0, Number((HostConfig.homeBannerOffset - n * step).toFixed(3))));
                wheel.accepted = true;
            }
        }
    }

    // 2. Quick Toggles (clean 3x2 grid)
    GlassCard {
        variant: "well"
        Layout.fillWidth: true
        padding: Constants.spaceMd

        GridLayout {
            Layout.fillWidth: true
            columns: 3
            rowSpacing: Constants.spaceSm
            columnSpacing: Constants.spaceSm

            Repeater {
                model: ScriptModel { values: root.quickTiles; objectProp: "id" }

                delegate: Item {
                    id: tile
                    required property var modelData
                    readonly property bool isHovered: tileMouse.containsMouse
                    readonly property color gStart: Qt.color(modelData.gradStart)
                    readonly property color gEnd: Qt.color(modelData.gradEnd)

                    Layout.fillWidth: true
                    implicitHeight: 50
                    opacity: modelData.enabled ? 1.0 : 0.50

                    scale: tileMouse.pressed ? 0.97 : 1.0
                    Behavior on scale { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }

                    Rectangle {
                        anchors.fill: parent
                        radius: Constants.radiusMd
                        color: tile.isHovered ? Theme.glassControlHover : Theme.glassControlFill

                        Behavior on color { ColorAnimation { duration: Constants.animFast } }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: Constants.radiusMd
                        opacity: tile.modelData.active
                            ? (tile.isHovered ? (Theme.isLight ? 0.42 : 0.40) : (Theme.isLight ? 0.30 : 0.28))
                            : (tile.isHovered ? (Theme.isLight ? 0.14 : 0.14) : 0.0)
                        visible: opacity > 0.005

                        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: tile.gStart }
                            GradientStop { position: 1.0; color: tile.gEnd }
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 11
                        anchors.rightMargin: 9
                        spacing: 9

                        Rectangle {
                            implicitWidth: 30
                            implicitHeight: 30
                            radius: 15
                            color: tile.modelData.active
                                ? Theme.alpha(tile.gStart, Theme.isLight ? 0.22 : 0.28)
                                : Theme.glassControlFill

                            Behavior on color { ColorAnimation { duration: Constants.animFast } }

                            Icon {
                                anchors.centerIn: parent
                                icon: tile.modelData.icon
                                size: 17
                                filled: tile.modelData.active
                                color: tile.modelData.active ? tile.gStart : Theme.textOnSurfaceVariant
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            spacing: 1

                            Text {
                                text: tile.modelData.label
                                color: Theme.textOnSurface
                                font.family: Constants.fontSans
                                font.pixelSize: Constants.fontSizeSm - 1
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            Text {
                                text: tile.modelData.sublabel
                                textFormat: Text.PlainText
                                color: tile.modelData.active ? Theme.textOnSurface : Theme.textOnSurfaceVariant
                                font.family: Constants.fontSans
                                font.pixelSize: Constants.fontSizeXs - 1
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                                opacity: tile.modelData.active ? 0.88 : 0.92
                            }
                        }

                        Icon {
                            visible: tile.modelData.expandable
                            icon: "chevron_right"
                            size: 16
                            color: tile.isHovered ? Theme.textOnSurface : Theme.textOnSurfaceVariant
                        }
                    }

                    MouseArea {
                        id: tileMouse
                        anchors.fill: parent
                        enabled: tile.modelData.enabled
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.triggerTile(tile.modelData.id)
                    }
                }
            }
        }
    }

    // 3. Flush Equal-Height Row: Media + Visualizer + Scrubber (left) | Audio & Night Light Sliders (right)
    RowLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: Constants.spaceMd

        // Left: Miniature Media + Bigger Cover + WaveMediaSlider + Centered Playback Controls
        GlassCard {
            variant: "well"
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 1
            padding: Constants.spaceMd

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 8

                // Centered empty state when nothing is playing
                Item {
                    visible: !MediaService.hasPlayer
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Column {
                        anchors.centerIn: parent
                        spacing: Constants.spaceSm

                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 52
                            height: 52
                            radius: 26
                            color: Theme.glassControlFill

                            Icon {
                                anchors.centerIn: parent
                                icon: "music_off"
                                size: 24
                                color: Theme.textOnSurfaceVariant
                            }
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "Nothing playing"
                            color: Theme.textOnSurface
                            font.family: Constants.fontSans
                            font.pixelSize: Constants.fontSizeSm
                            font.weight: Font.DemiBold
                        }
                    }
                }

                // Top: Bigger cover art + Title/Artist + Expand to Media section
                RowLayout {
                    visible: MediaService.hasPlayer
                    Layout.fillWidth: true
                    spacing: Constants.spaceMd

                    ClippingRectangle {
                        implicitWidth: 60
                        implicitHeight: 60
                        radius: Constants.radiusMd
                        color: Theme.glassControlFill

                        Image {
                            id: miniArt
                            anchors.fill: parent
                            source: MediaService.artUrl
                            fillMode: Image.PreserveAspectCrop
                            sourceSize.width: 128
                            sourceSize.height: 128
                            visible: MediaService.hasPlayer && status === Image.Ready
                            asynchronous: true
                            cache: false
                            smooth: true
                        }

                        Icon {
                            anchors.centerIn: parent
                            visible: MediaService.artUrl.length === 0 || miniArt.status !== Image.Ready
                            icon: "album"
                            size: 26
                            color: MediaService.coverPrimary
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: 2

                        Text {
                            text: MediaService.title.length > 0 ? MediaService.title : MediaService.identity
                            textFormat: Text.PlainText
                            color: Theme.textOnSurface
                            font.family: Constants.fontSans
                            font.pixelSize: Constants.fontSizeSm
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                            maximumLineCount: 2
                            wrapMode: Text.Wrap
                            Layout.fillWidth: true
                        }

                        Text {
                            visible: MediaService.artist.length > 0
                            text: MediaService.artist
                            textFormat: Text.PlainText
                            color: Theme.textOnSurfaceVariant
                            font.family: Constants.fontSans
                            font.pixelSize: Constants.fontSizeXs
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }

                    GlassButton {
                        icon: "open_in_full"
                        iconOnly: true
                        iconSize: 14
                        implicitWidth: 28
                        implicitHeight: 28
                        Layout.alignment: Qt.AlignTop
                        onClicked: root.openSectionRequested("media")
                    }
                }

                // Middle: WaveMediaSlider scrubber with cover-art colors & timestamps
                ColumnLayout {
                    visible: MediaService.hasPlayer && MediaService.length > 0
                    Layout.fillWidth: true
                    spacing: 0

                    WaveMediaSlider {
                        Layout.fillWidth: true
                        from: 0
                        to: Math.max(1, MediaService.length)
                        value: Math.min(MediaService.position, MediaService.length)
                        playing: MediaService.isPlaying
                        active: root.panelActive
                        color1: MediaService.coverPrimary
                        color2: MediaService.coverTertiary
                        color3: MediaService.coverSecondary
                        thumbGlow: 0.14
                        onMoved: (v) => MediaService.seekTo(v)
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 6
                        Layout.rightMargin: 6

                        Text {
                            text: MediaService.formatTime(MediaService.position)
                            color: Theme.textOnSurfaceVariant
                            font.family: Constants.fontMono
                            font.pixelSize: Constants.fontSizeXs - 2
                            font.features: ({ "tnum": 1 })
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            text: MediaService.formatTime(MediaService.length)
                            color: Theme.textOnSurfaceVariant
                            font.family: Constants.fontMono
                            font.pixelSize: Constants.fontSizeXs - 2
                            font.features: ({ "tnum": 1 })
                        }
                    }
                }

                // Bottom: Bigger, centered playback controls
                RowLayout {
                    visible: MediaService.hasPlayer
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    spacing: Constants.spaceSm

                    Item { Layout.fillWidth: true }

                    GlassButton {
                        icon: "skip_previous"
                        iconOnly: true
                        iconSize: 20
                        implicitWidth: 40
                        implicitHeight: 34
                        opacity: MediaService.canPrevious ? 1.0 : 0.45
                        onClicked: MediaService.previous()
                    }

                    GlassButton {
                        icon: MediaService.isPlaying ? "pause" : "play_arrow"
                        iconOnly: true
                        iconSize: 22
                        active: true
                        implicitWidth: 54
                        implicitHeight: 36
                        onClicked: MediaService.playPause()
                    }

                    GlassButton {
                        icon: "skip_next"
                        iconOnly: true
                        iconSize: 20
                        implicitWidth: 40
                        implicitHeight: 34
                        opacity: MediaService.canNext ? 1.0 : 0.45
                        onClicked: MediaService.next()
                    }

                    Item { Layout.fillWidth: true }
                }
            }
        }

        // Right: Volume, Night Light & Laptop Sliders (flush height with Media card)
        GlassCard {
            variant: "well"
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 1
            padding: Constants.spaceMd

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 10

                // Volume row
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Constants.spaceSm

                    GlassButton {
                        icon: AudioService.volumeIcon
                        iconOnly: true
                        active: AudioService.muted
                        iconSize: 17
                        implicitWidth: 34
                        implicitHeight: 34
                        Layout.alignment: Qt.AlignBottom
                        onClicked: AudioService.toggleMute()
                    }

                    GlassSlider {
                        Layout.fillWidth: true
                        label: AudioService.sinkName
                        valueText: AudioService.muted ? "Muted" : (AudioService.volumePercent + "%")
                        from: 0.0
                        to: 1.0
                        stepSize: 0.02
                        value: AudioService.muted ? 0.0 : Math.min(1.0, AudioService.volume)
                        onMoved: (v) => AudioService.setVolume(v)

                        // The muted slider sits at 0, so a wheel step from there would lose the stored volume
                        MouseArea {
                            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                            height: 20
                            enabled: AudioService.muted
                            acceptedButtons: Qt.NoButton
                            onWheel: (event) => { if (mutedWheel.steps(event) > 0) AudioService.toggleMute(); }
                            WheelStepper { id: mutedWheel }
                        }
                    }

                    GlassButton {
                        icon: "chevron_right"
                        iconOnly: true
                        iconSize: 16
                        implicitWidth: 28
                        implicitHeight: 28
                        Layout.alignment: Qt.AlignBottom
                        onClicked: root.openSectionRequested("audio")
                    }
                }

                // Night Light temperature slider (fuller bar = warmer screen: 6500K left -> 3000K right)
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Constants.spaceSm
                    opacity: NightLightService.available ? 1.0 : 0.50

                    GlassButton {
                        icon: NightLightService.enabled ? "bedtime" : "wb_twilight"
                        iconOnly: true
                        active: NightLightService.enabled
                        iconSize: 17
                        implicitWidth: 34
                        implicitHeight: 34
                        Layout.alignment: Qt.AlignBottom
                        onClicked: NightLightService.toggle()
                    }

                    GlassSlider {
                        Layout.fillWidth: true
                        label: "Night Light"
                        valueText: NightLightService.temperature + "K"
                        from: 0
                        to: NightLightService.maxTemp - NightLightService.minTemp
                        stepSize: 50
                        value: NightLightService.maxTemp - NightLightService.temperature
                        accentColor: "#fde68a"
                        accentColorEnd: "#f97316"
                        onMoved: (v) => {
                            NightLightService.setTemperature(NightLightService.maxTemp - Math.round(v));
                            if (!NightLightService.enabled && NightLightService.available) {
                                NightLightService.setEnabled(true);
                            }
                        }
                    }
                }

                // Laptop-portable Brightness slider
                RowLayout {
                    visible: HostConfig.showBrightness
                    Layout.fillWidth: true
                    spacing: Constants.spaceSm

                    GlassButton {
                        icon: BrightnessService.brightnessIcon
                        iconOnly: true
                        iconSize: 17
                        implicitWidth: 34
                        implicitHeight: 34
                        Layout.alignment: Qt.AlignBottom
                        onClicked: BrightnessService.setLevel(BrightnessService.level > 0.5 ? 0.35 : 0.85)
                    }

                    GlassSlider {
                        Layout.fillWidth: true
                        label: BrightnessService.isMock ? "Brightness (Preview)" : "Brightness"
                        valueText: BrightnessService.percent + "%"
                        from: 0.05
                        to: 1.0
                        stepSize: 0.05
                        value: BrightnessService.level
                        onMoved: (v) => BrightnessService.setLevel(v)
                    }
                }

                // Compact live battery footer (laptop / laptopPreviewMode)
                Rectangle {
                    visible: HostConfig.showBattery
                    Layout.fillWidth: true
                    implicitHeight: 36
                    radius: Constants.radiusSm
                    color: Theme.glassControlFill

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: Constants.spaceSm

                        Icon {
                            icon: PowerService.batteryIcon
                            size: 17
                            filled: true
                            color: PowerService.isLow ? Theme.error : Theme.primary
                        }

                        Text {
                            text: PowerService.statusText
                            color: Theme.textOnSurface
                            font.family: Constants.fontSans
                            font.pixelSize: Constants.fontSizeXs
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        Text {
                            text: PowerService.percentage + "%"
                            color: PowerService.isLow ? Theme.error : Theme.primary
                            font.family: Constants.fontMono
                            font.pixelSize: Constants.fontSizeXs
                            font.weight: Font.DemiBold
                            font.features: ({ "tnum": 1 })
                        }
                    }
                }

                // Quick weather glance subsection below the sliders
                Rectangle {
                    visible: WeatherService.ready
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumHeight: 54
                    implicitHeight: 54
                    radius: Constants.radiusMd
                    color: weatherGlanceMouse.containsMouse ? Theme.glassControlHover : Theme.glassControlFill

                    Behavior on color { ColorAnimation { duration: Constants.animFast } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 11
                        anchors.rightMargin: 9
                        spacing: 10

                        Rectangle {
                            implicitWidth: 38
                            implicitHeight: 38
                            radius: Constants.radiusSm
                            color: Theme.alpha(Theme.primary, Theme.isLight ? 0.16 : 0.18)

                            Icon {
                                anchors.centerIn: parent
                                icon: WeatherService.conditionIcon
                                size: 22
                                filled: true
                                color: Theme.primary
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            spacing: 2

                            Text {
                                text: WeatherService.fullLocation
                                color: Theme.textOnSurface
                                font.family: Constants.fontSans
                                font.pixelSize: Constants.fontSizeSm - 1
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            Text {
                                text: WeatherService.conditionLabel
                                color: Theme.textOnSurfaceVariant
                                font.family: Constants.fontMono
                                font.pixelSize: Constants.fontSizeXs - 1
                                font.features: ({ "tnum": 1 })
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }

                        Text {
                            text: Math.round(WeatherService.tempC) + "°C"
                            color: Theme.textOnSurface
                            font.family: Constants.fontMono
                            font.pixelSize: Constants.fontSizeLg
                            font.weight: Font.DemiBold
                            font.features: ({ "tnum": 1 })
                        }

                        Icon {
                            icon: "chevron_right"
                            size: 16
                            color: weatherGlanceMouse.containsMouse ? Theme.textOnSurface : Theme.textOnSurfaceVariant
                        }
                    }

                    MouseArea {
                        id: weatherGlanceMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.openSectionRequested("weather")
                    }
                }
            }
        }
    }
}
