import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import "../../config"
import "../../components"
import "../../services"

Item {
    id: root

    property int pillWidth: 268
    property real shadowSpread: 10
    property string kind: "toggle"       // "meter" | "toggle" | "media" | "privacy"
    property string icon: "info"
    property string title: ""
    property string subtitle: ""
    property string valueText: ""
    property real progress: -1.0
    property bool active: true
    property string tone: "accent"       // "accent" | "media" | "danger" | "muted"
    property string artUrl: ""
    property bool closing: false
    property string exitDirection: "right"       // "right" | "left"
    property real timerProgress: 0.0

    property bool _entered: false
    Component.onCompleted: Qt.callLater(() => { _entered = true; })

    readonly property bool shown: _entered && !closing
    readonly property int contentHeight: OsdService.pillHeight

    readonly property color accentStart: {
        if (tone === "danger") return Theme.error;
        if (tone === "media") return MediaService.coverPrimary;
        if (tone === "muted") return Theme.textOnSurfaceVariant;
        return Theme.primary;
    }

    readonly property color accentEnd: {
        if (tone === "danger") return "#ff4d6d";
        if (tone === "media") return MediaService.coverTertiary;
        if (tone === "muted") return Theme.textOnSurfaceVariant;
        return Theme.tertiary;
    }

    readonly property real clampedProgress: Math.max(0.0, Math.min(1.0, progress))
    readonly property color spotColor: Theme.mixColor(accentStart, accentEnd, clampedProgress)

    readonly property color badgeBg: active
        ? Theme.alpha(accentStart, Theme.isLight ? 0.19 : 0.24)
        : Theme.glassControlFill

    readonly property color badgeFg: active
        ? accentStart
        : Theme.textOnSurfaceVariant

    implicitWidth: pillWidth
    implicitHeight: contentHeight
    width: pillWidth
    height: contentHeight

    opacity: (!root._entered || root.closing) ? 0.0 : 1.0

    Behavior on opacity {
        NumberAnimation { duration: root.closing ? 115 : 145; easing.type: Easing.OutCubic }
    }

    transform: Translate {
        x: (!root._entered || root.closing) ? (root.exitDirection === "left" ? -30 : 30) : 0
        Behavior on x {
            NumberAnimation { duration: root.closing ? 115 : 145; easing.type: Easing.OutCubic }
        }
    }

    GlassSurface {
        anchors.fill: parent
        anchors.margins: -root.shadowSpread
        radius: Math.min(HostConfig.glassCornerRadius, Constants.radiusLg)
        shadowSpread: root.shadowSpread
        bevelWidth: Math.min(HostConfig.glassBevelWidth, 14)
        elevated: true
        // Click-through overlay: disable pointer hover tracking so GlassSurface caches via layer.enabled
        pointerGlowOverride: 0.0

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 11
            anchors.rightMargin: 12
            anchors.topMargin: 9
            anchors.bottomMargin: 9
            spacing: 11

            // Left icon / cover-art badge
            Item {
                Layout.preferredWidth: 36
                Layout.preferredHeight: 36
                Layout.alignment: Qt.AlignVCenter

                // Media cover art when available
                ClippingRectangle {
                    anchors.fill: parent
                    radius: 10
                    color: Theme.glassControlFill
                    visible: root.kind === "media" && root.artUrl.length > 0 && coverImg.status === Image.Ready

                    Image {
                        id: coverImg
                        anchors.fill: parent
                        source: root.kind === "media" ? root.artUrl : ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: false
                        sourceSize: Qt.size(72, 72)
                    }

                    // Subtle bottom-right play/pause indicator dot on cover art
                    Rectangle {
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: 2
                        width: 15
                        height: 15
                        radius: 7.5
                        color: Theme.alpha("#080a10", 0.72)

                        Icon {
                            anchors.centerIn: parent
                            icon: root.icon
                            size: 11
                            filled: true
                            color: "#ffffff"
                        }
                    }
                }

                // Tinted squircle icon badge (all non-art OSDs & media fallback)
                Rectangle {
                    anchors.fill: parent
                    radius: 11
                    color: root.badgeBg
                    visible: !(root.kind === "media" && root.artUrl.length > 0 && coverImg.status === Image.Ready)

                    Behavior on color {
                        ColorAnimation { duration: Constants.animFast }
                    }

                    Icon {
                        anchors.centerIn: parent
                        icon: root.icon
                        size: 20
                        filled: true
                        color: root.badgeFg
                    }
                }
            }

            // Right text + meter / subtitle stack
            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.alignment: Qt.AlignVCenter
                spacing: root.kind === "meter" ? 6 : 2

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: root.title
                        textFormat: Text.PlainText
                        color: Theme.textOnSurface
                        font.family: Constants.fontSans
                        font.pixelSize: Constants.fontSizeSm
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                    }

                    // Meter numeric readout (tabular figures, matching current gradient position color)
                    Text {
                        visible: root.kind === "meter" && root.valueText.length > 0
                        text: root.valueText
                        textFormat: Text.PlainText
                        color: root.active ? root.spotColor : Theme.textOnSurfaceVariant
                        font.family: Constants.fontMono
                        font.pixelSize: Constants.fontSizeXs
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })

                        Behavior on color {
                            ColorAnimation { duration: 110; easing.type: Easing.OutCubic }
                        }
                    }

                    // Toggle / Media / Privacy state chip
                    Rectangle {
                        visible: root.kind !== "meter" && root.valueText.length > 0
                        implicitWidth: stateLabel.implicitWidth + 12
                        implicitHeight: 19
                        radius: 9.5
                        color: root.badgeBg

                        Behavior on color {
                            ColorAnimation { duration: Constants.animFast }
                        }

                        Text {
                            id: stateLabel
                            anchors.centerIn: parent
                            text: root.valueText
                            textFormat: Text.PlainText
                            color: root.badgeFg
                            font.family: Constants.fontSans
                            font.pixelSize: Constants.fontSizeXs
                            font.weight: Font.DemiBold
                        }
                    }
                }

                // Meter progress bar (native Rectangle + Gradient, animated only on discrete value changes)
                Rectangle {
                    visible: root.kind === "meter"
                    Layout.fillWidth: true
                    implicitHeight: 6
                    radius: 3
                    color: Theme.sliderTrackFill

                    Rectangle {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        height: parent.height
                        radius: 3
                        visible: width > 0.5
                        width: {
                            const p = root.clampedProgress;
                            if (p <= 0.005) return 0;
                            return Math.max(6, parent.width * p);
                        }

                        Behavior on width {
                            NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
                        }

                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: root.accentStart }
                            GradientStop { position: 1.0; color: root.spotColor }
                        }
                    }
                }

                // Subtitle for toggle / media / privacy OSDs
                Text {
                    visible: root.kind !== "meter" && root.subtitle.length > 0
                    text: root.subtitle
                    textFormat: Text.PlainText
                    color: Theme.textOnSurfaceVariant
                    font.family: Constants.fontSans
                    font.pixelSize: Constants.fontSizeXs
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                }
            }
        }
    }

    // Subtle bottom edgeglow countdown bar (<=30 Hz)
    EdgeGlow {
        visible: root.timerProgress > 0.005 && !root.closing
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.leftMargin: 14
        anchors.bottomMargin: 1
        width: Math.max(0, (parent.width - 28) * Math.max(0.0, Math.min(1.0, root.timerProgress)))
        height: 14

        colorStart: root.accentStart
        colorEnd: root.kind === "meter" ? root.spotColor : root.accentEnd
        lineThickness: 1.8
        glowStrength: Theme.isLight ? 0.16 : 0.22
    }
}
