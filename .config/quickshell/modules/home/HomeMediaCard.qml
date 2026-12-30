import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import "../../config"
import "../../components"
import "../../services"

ColumnLayout {
    id: root

    property bool panelActive: true

    spacing: Constants.spaceMd

    readonly property bool isWave: HostConfig.visualizerStyle === "wave"

    // Empty state
    GlassCard {
        visible: !MediaService.hasPlayer
        variant: "well"
        Layout.fillWidth: true
        Layout.fillHeight: true
        padding: Constants.spaceXl

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            Column {
                anchors.centerIn: parent
                spacing: Constants.spaceMd

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 68
                    height: 68
                    radius: 34
                    color: Theme.glassControlFill

                    Icon {
                        anchors.centerIn: parent
                        icon: "music_off"
                        size: 32
                        color: Theme.textOnSurfaceVariant
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Nothing playing"
                    color: Theme.textOnSurface
                    font.family: Constants.fontSans
                    font.pixelSize: Constants.fontSizeLg
                    font.weight: Font.DemiBold
                }
            }
        }
    }

    // Active Player Hero Card with subtle album-art atmospheric backdrop
    ClippingRectangle {
        id: heroCard
        visible: MediaService.hasPlayer
        Layout.fillWidth: true
        implicitHeight: heroCol.implicitHeight + Constants.spaceLg * 2
        radius: 20
        color: Theme.glassWellFill

        readonly property color scrimBase: Theme.isLight
            ? Theme.mixColor(Theme.surfaceBright, "#ffffff", 0.65)
            : Qt.rgba(0.03, 0.04, 0.07, 1.0)

        // Soft album cover tint backdrop
        Image {
            id: backdropArt
            anchors.fill: parent
            source: MediaService.artUrl
            fillMode: Image.PreserveAspectCrop
            opacity: Theme.isLight ? 0.18 : 0.26
            visible: status === Image.Ready
            asynchronous: true
            cache: false
            smooth: true
            sourceSize.width: 240
            sourceSize.height: 240
        }

        // Faint left-to-right gradiented shadow matching HomeOverviewSection's wallpaper toast
        Rectangle {
            anchors.fill: parent
            visible: backdropArt.visible
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.00; color: Theme.alpha(heroCard.scrimBase, Theme.isLight ? 0.34 : 0.86) }
                GradientStop { position: 0.42; color: Theme.alpha(heroCard.scrimBase, Theme.isLight ? 0.20 : 0.62) }
                GradientStop { position: 0.72; color: Theme.alpha(heroCard.scrimBase, Theme.isLight ? 0.06 : 0.24) }
                GradientStop { position: 1.00; color: Theme.alpha(heroCard.scrimBase, Theme.isLight ? 0.00 : 0.04) }
            }
        }

        ColumnLayout {
            id: heroCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Constants.spaceLg
            spacing: Constants.spaceMd

            // Top row: player identity & multi-player pills
            RowLayout {
                Layout.fillWidth: true
                spacing: Constants.spaceSm

                Icon {
                    icon: MediaService.isPlaying ? "graphic_eq" : "music_note"
                    size: 16
                    filled: true
                    color: MediaService.coverPrimary
                }

                Text {
                    text: MediaService.identity
                    textFormat: Text.PlainText
                    color: Theme.textOnSurfaceVariant
                    font.family: Constants.fontSans
                    font.pixelSize: Constants.fontSizeXs
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }

                Row {
                    visible: MediaService.players.length > 1
                    spacing: 6

                    Repeater {
                        model: MediaService.players

                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool selected: modelData === MediaService.activePlayer

                            implicitWidth: plText.implicitWidth + 14
                            implicitHeight: 22
                            radius: 11
                            color: selected
                                ? Theme.alpha(MediaService.coverPrimary, 0.28)
                                : Theme.glassControlFill

                            Text {
                                id: plText
                                anchors.centerIn: parent
                                text: modelData.identity || "Player"
                                textFormat: Text.PlainText
                                color: selected ? Theme.textOnSurface : Theme.textOnSurfaceVariant
                                font.family: Constants.fontSans
                                font.pixelSize: Constants.fontSizeXs - 1
                                font.weight: selected ? Font.DemiBold : Font.Normal
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: MediaService.selectPlayer(modelData)
                            }
                        }
                    }
                }
            }

            // Cover art + metadata
            RowLayout {
                Layout.fillWidth: true
                spacing: Constants.spaceLg

                ClippingRectangle {
                    implicitWidth: 108
                    implicitHeight: 108
                    radius: Constants.radiusMd
                    color: Theme.glassControlFill

                    Image {
                        id: coverArt
                        anchors.fill: parent
                        source: MediaService.artUrl
                        fillMode: Image.PreserveAspectCrop
                        sourceSize.width: 216
                        sourceSize.height: 216
                        visible: status === Image.Ready
                        asynchronous: true
                        cache: false
                        smooth: true
                        mipmap: true
                    }

                    Icon {
                        anchors.centerIn: parent
                        visible: MediaService.artUrl.length === 0 || coverArt.status !== Image.Ready
                        icon: "album"
                        size: 42
                        color: MediaService.coverPrimary
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: 5

                    Text {
                        text: MediaService.title.length > 0 ? MediaService.title : MediaService.identity
                        textFormat: Text.PlainText
                        color: Theme.textOnSurface
                        font.family: Constants.fontSans
                        font.pixelSize: Constants.fontSizeLg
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
                        font.pixelSize: Constants.fontSizeSm
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    Text {
                        visible: MediaService.album.length > 0
                        text: MediaService.album
                        textFormat: Text.PlainText
                        color: Theme.alpha(Theme.textOnSurfaceVariant, 0.72)
                        font.family: Constants.fontSans
                        font.pixelSize: Constants.fontSizeXs
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
            }

            // WaveMediaSlider scrubber
            ColumnLayout {
                visible: MediaService.length > 0
                Layout.fillWidth: true
                spacing: 2

                WaveMediaSlider {
                    Layout.fillWidth: true
                    from: 0
                    to: Math.max(1, MediaService.length)
                    value: Math.min(MediaService.position, MediaService.length)
                    playing: MediaService.isPlaying
                    active: root.panelActive
                    maxWaveHeight: Math.round(HostConfig.mediaWaveHeight * 1.5)
                    color1: MediaService.coverPrimary
                    color2: MediaService.coverTertiary
                    color3: MediaService.coverSecondary
                    thumbGlow: 0.16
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
                        font.pixelSize: Constants.fontSizeXs
                        font.features: ({ "tnum": 1 })
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        text: MediaService.formatTime(MediaService.length)
                        color: Theme.textOnSurfaceVariant
                        font.family: Constants.fontMono
                        font.pixelSize: Constants.fontSizeXs
                        font.features: ({ "tnum": 1 })
                    }
                }
            }

            // Transport Controls
            RowLayout {
                Layout.fillWidth: true
                spacing: Constants.spaceMd

                Item { Layout.fillWidth: true }

                GlassButton {
                    icon: "skip_previous"
                    iconOnly: true
                    iconSize: 22
                    implicitWidth: 46
                    implicitHeight: 40
                    opacity: MediaService.canPrevious ? 1.0 : 0.45
                    onClicked: MediaService.previous()
                }

                GlassButton {
                    icon: MediaService.isPlaying ? "pause" : "play_arrow"
                    iconOnly: true
                    iconSize: 24
                    active: true
                    implicitWidth: 72
                    implicitHeight: 42
                    onClicked: MediaService.playPause()
                }

                GlassButton {
                    icon: "skip_next"
                    iconOnly: true
                    iconSize: 22
                    implicitWidth: 46
                    implicitHeight: 40
                    opacity: MediaService.canNext ? 1.0 : 0.45
                    onClicked: MediaService.next()
                }

                Item { Layout.fillWidth: true }
            }
        }
    }

    // Full-Height Live Cava Visualizer Card (fills remaining space cleanly)
    GlassCard {
        visible: MediaService.hasPlayer
        variant: "well"
        Layout.fillWidth: true
        Layout.fillHeight: true
        padding: Constants.spaceMd

        RowLayout {
            Layout.fillWidth: true
            spacing: Constants.spaceSm

            Icon {
                icon: root.isWave ? "waves" : "equalizer"
                size: 16
                filled: true
                color: MediaService.coverPrimary
            }

            Text {
                text: "Audio Spectrum"
                color: Theme.textOnSurface
                font.family: Constants.fontSans
                font.pixelSize: Constants.fontSizeSm
                font.weight: Font.DemiBold
                Layout.fillWidth: true
            }

            GlassButton {
                label: root.isWave ? "Wave" : "Bars"
                icon: root.isWave ? "waves" : "equalizer"
                iconSize: 14
                horizontalPadding: 10
                verticalPadding: 4
                implicitHeight: 28
                onClicked: HostConfig.toggleVisualizerStyle()
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            implicitHeight: 78

            Loader {
                anchors.fill: parent
                active: root.panelActive && MediaService.hasPlayer
                sourceComponent: root.isWave ? homeWaveComp : homeBarsComp
            }

            Component {
                id: homeBarsComp

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    spacing: 8

                    Repeater {
                        model: VisualizerService.bandCount

                        delegate: Item {
                            required property int index
                            readonly property real level: {
                                const b = VisualizerService.smoothBands;
                                return (b && index < b.length) ? b[index] : 0.0;
                            }
                            readonly property real bandT: index / Math.max(1, VisualizerService.bandCount - 1)

                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(12, parent.width)
                                height: Math.round(6 + Math.pow(parent.level, 0.85) * Math.max(24, parent.height - 12))
                                radius: width * 0.5
                                color: {
                                    if (!VisualizerService.hasSignal) return Theme.alpha(Theme.textOnSurfaceVariant, 0.35);
                                    return parent.bandT < 0.5
                                        ? Theme.mixColor(MediaService.coverPrimary, MediaService.coverSecondary, parent.bandT * 2.0)
                                        : Theme.mixColor(MediaService.coverSecondary, MediaService.coverTertiary, (parent.bandT - 0.5) * 2.0);
                                }

                                Behavior on color { ColorAnimation { duration: 320 } }
                            }
                        }
                    }
                }
            }

            Component {
                id: homeWaveComp

                BarWave {
                    anchors.fill: parent
                    idleColor: Theme.alpha(Theme.textOnSurfaceVariant, 0.35)
                    waveScale: Math.min(1.25, HostConfig.barWaveScale)
                }
            }
        }
    }
}
