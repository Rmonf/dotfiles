import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import "../../../config"
import "../../../components"
import "../../../services"

GlassPopover {
    id: root

    surfaceName: "popover-media"
    popoverWidth: 316

    ColumnLayout {
        width: parent.width
        spacing: Constants.spaceMd

        // Header row: player identity & optional multi-player switcher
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
                text: MediaService.hasPlayer ? MediaService.identity : "Media"
                textFormat: Text.PlainText
                color: Theme.textOnSurfaceVariant
                font.family: Constants.fontSans
                font.pixelSize: Constants.fontSizeXs
                font.weight: Font.DemiBold
                Layout.fillWidth: true
                elide: Text.ElideRight
            }

            Row {
                visible: MediaService.players.length > 1
                spacing: 4

                Repeater {
                    model: MediaService.players

                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool selected: modelData === MediaService.activePlayer

                        width: selected ? 14 : 6
                        height: 6
                        radius: 3
                        color: selected ? MediaService.coverPrimary : Theme.alpha(Theme.textOnSurface, 0.3)

                        Behavior on width { NumberAnimation { duration: Constants.animFast } }

                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -4
                            cursorShape: Qt.PointingHandCursor
                            onClicked: MediaService.selectPlayer(modelData)
                        }
                    }
                }
            }
        }

        // Empty state
        GlassCard {
            visible: !MediaService.hasPlayer
            variant: "well"
            Layout.fillWidth: true
            padding: Constants.spaceLg

            Item {
                Layout.fillWidth: true
                implicitHeight: emptyCol.implicitHeight

                Column {
                    id: emptyCol
                    anchors.centerIn: parent
                    spacing: Constants.spaceSm

                    Icon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        icon: "music_off"
                        size: 24
                        color: Theme.textOnSurfaceVariant
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Nothing playing"
                        color: Theme.textOnSurface
                        font.family: Constants.fontSans
                        font.pixelSize: Constants.fontSizeSm
                        font.weight: Font.Medium
                    }
                }
            }
        }

        // Track card (GPU-antialiased cover art + title + artist)
        GlassCard {
            visible: MediaService.hasPlayer
            variant: "well"
            Layout.fillWidth: true
            padding: Constants.spaceMd

            RowLayout {
                Layout.fillWidth: true
                spacing: Constants.spaceMd

                ClippingRectangle {
                    width: 56
                    height: 56
                    radius: Constants.radiusSm
                    color: Theme.glassControlFill

                    Image {
                        id: popoverArt
                        anchors.fill: parent
                        source: MediaService.artUrl
                        fillMode: Image.PreserveAspectCrop
                        sourceSize.width: 128
                        sourceSize.height: 128
                        visible: status === Image.Ready
                        asynchronous: true
                        cache: false
                        smooth: true
                        mipmap: true
                    }

                    Icon {
                        anchors.centerIn: parent
                        visible: MediaService.artUrl.length === 0 || popoverArt.status !== Image.Ready
                        icon: "album"
                        size: 26
                        color: MediaService.coverPrimary
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: 3

                    Text {
                        text: MediaService.title.length > 0 ? MediaService.title : MediaService.identity
                        textFormat: Text.PlainText
                        color: Theme.textOnSurface
                        font.family: Constants.fontSans
                        font.pixelSize: Constants.fontSizeMd
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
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

                    Text {
                        visible: MediaService.album.length > 0
                        text: MediaService.album
                        textFormat: Text.PlainText
                        color: Theme.alpha(Theme.textOnSurfaceVariant, 0.72)
                        font.family: Constants.fontSans
                        font.pixelSize: Constants.fontSizeXs - 1
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
            }
        }

        // Samsung One UI-inspired layered wave scrubber with cover-art colors
        ColumnLayout {
            visible: MediaService.hasPlayer && MediaService.length > 0
            Layout.fillWidth: true
            spacing: 2

            WaveMediaSlider {
                Layout.fillWidth: true
                from: 0
                to: Math.max(1, MediaService.length)
                value: Math.min(MediaService.position, MediaService.length)
                playing: MediaService.isPlaying
                active: root.open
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
                    font.family: HostConfig.fontFor("media", Constants.fontSans)
                    font.pixelSize: Constants.fontSizeXs - 1
                    font.features: ({ "tnum": 1 })
                }

                Item { Layout.fillWidth: true }

                Text {
                    text: MediaService.formatTime(MediaService.length)
                    color: Theme.textOnSurfaceVariant
                    font.family: HostConfig.fontFor("media", Constants.fontSans)
                    font.pixelSize: Constants.fontSizeXs - 1
                    font.features: ({ "tnum": 1 })
                }
            }
        }

        // Transport controls
        RowLayout {
            visible: MediaService.hasPlayer
            Layout.fillWidth: true
            spacing: Constants.spaceSm

            Item { Layout.fillWidth: true }

            GlassButton {
                icon: "skip_previous"
                iconOnly: true
                iconSize: 20
                implicitWidth: 40
                implicitHeight: 38
                opacity: MediaService.canPrevious ? 1.0 : 0.45
                onClicked: MediaService.previous()
            }

            GlassButton {
                icon: MediaService.isPlaying ? "pause" : "play_arrow"
                iconOnly: true
                iconSize: 22
                active: true
                implicitWidth: 52
                implicitHeight: 40
                onClicked: MediaService.playPause()
            }

            GlassButton {
                icon: "skip_next"
                iconOnly: true
                iconSize: 20
                implicitWidth: 40
                implicitHeight: 38
                opacity: MediaService.canNext ? 1.0 : 0.45
                onClicked: MediaService.next()
            }

            Item { Layout.fillWidth: true }
        }
    }
}

