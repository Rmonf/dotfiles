import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import "../../config"
import "../../components"
import "../../services"

RowLayout {
    id: root

    readonly property string barSection: "left"
    readonly property string badgeMode: HostConfig.mediaBadgeMode
    readonly property bool useArtBadge: badgeMode === "art" || badgeMode === "art+bars"
    readonly property bool useLeadingBars: badgeMode === "bars"
    readonly property bool useTrailingBars: badgeMode === "art+bars"
    readonly property bool showSeparateViz: badgeMode === "art"
    readonly property bool hasArtImage: useArtBadge && MediaService.artUrl.length > 0 && coverImage.status === Image.Ready

    spacing: 6

    BarPill {
        id: mediaPill
        widgetId: "media"
        text: MediaService.barLabel
        maxTextWidth: root.showSeparateViz ? 116 : 148
        active: HostConfig.activePopover === "media"
        leftPadding: root.useArtBadge ? 4 : 9
        rightPadding: root.useTrailingBars ? 9 : 10

        onLeftClicked: (section) => HostConfig.togglePopover("media", section)
        onRightClicked: MediaService.playPause()
        onMiddleClicked: MediaService.next()

        leadingContent: [
            // Concentric rounded cover art thumbnail (18x18 inside 26px pill)
            ClippingRectangle {
                visible: root.useArtBadge
                width: 18
                height: 18
                radius: 9
                color: Theme.alpha(Theme.primary, Theme.isLight ? 0.20 : 0.24)

                Image {
                    id: coverImage
                    anchors.fill: parent
                    source: root.useArtBadge ? MediaService.artUrl : ""
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: 48
                    sourceSize.height: 48
                    asynchronous: true
                    cache: false
                    smooth: true
                    mipmap: true
                    visible: status === Image.Ready
                }

                Icon {
                    anchors.centerIn: parent
                    visible: !root.hasArtImage
                    icon: MediaService.hasPlayer ? "album" : "music_off"
                    size: 13
                    filled: MediaService.isPlaying
                    color: mediaPill.active ? mediaPill.activeFg : Theme.primary
                }
            },

            // Compact live mini-EQ on the left (bars mode only)
            Loader {
                active: root.useLeadingBars
                visible: active
                sourceComponent: Component {
                    MiniEqBars {
                        activePill: mediaPill.active
                        activeColor: mediaPill.activeFg
                    }
                }
            }
        ]

        // Compact live mini-EQ on the right of the title (art+bars mode only)
        Loader {
            active: root.useTrailingBars
            visible: active
            sourceComponent: Component {
                MiniEqBars {
                    activePill: mediaPill.active
                    activeColor: mediaPill.activeFg
                }
            }
        }
    }

    Loader {
        active: root.showSeparateViz
        visible: active
        sourceComponent: Component {
            CavaVisualizer {
                onLeftClicked: HostConfig.togglePopover("media", root.barSection)
                onRightClicked: MediaService.playPause()
            }
        }
    }
}
