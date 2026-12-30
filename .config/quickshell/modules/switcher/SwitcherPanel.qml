import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../../config"
import "../../components"
import "../../services"

PanelWindow {
    id: root

    readonly property int cardWidth: 448
    readonly property int cardHeight: 296
    readonly property int cardTopY: 18
    readonly property int infoBarWidth: 520
    readonly property int infoBarHeight: 42
    readonly property int infoBarGap: 18
    readonly property real shadowSpread: 14

    readonly property int screenWidth: screen ? screen.width : 1920
    // Wide enough for center card + 2 receding cards on each side (+ shadow & 3D tilt headroom)
    readonly property int stageWidth: Math.min(screenWidth - 40, 1520)
    readonly property int stageHeight: cardTopY + cardHeight + infoBarGap + infoBarHeight + 18

    // Smoothly cycling matugen spectrum colors tied to selection movement
    readonly property var accentRing: [
        Theme.primary,
        Theme.tertiary,
        Theme.mixColor(Theme.primary, Theme.tertiary, 0.50),
        Theme.secondary,
        Theme.mixColor(Theme.tertiary, Theme.error, 0.45),
        Theme.mixColor(Theme.primary, Theme.secondary, 0.50)
    ]

    readonly property int colorIdx: ((SwitcherService.selectedIndex % accentRing.length) + accentRing.length) % accentRing.length
    readonly property int nextColorIdx: (colorIdx + 1) % accentRing.length

    property color activeAccentStart: accentRing[colorIdx]
    property color activeAccentEnd: accentRing[nextColorIdx]

    Behavior on activeAccentStart {
        ColorAnimation { duration: 180; easing.type: Easing.OutCubic }
    }
    Behavior on activeAccentEnd {
        ColorAnimation { duration: 180; easing.type: Easing.OutCubic }
    }

    property bool _entered: false

    Component.onCompleted: {
        Qt.callLater(() => {
            root._entered = true;
            keyScope.forceActiveFocus();
        });
    }

    // Thumbnails start from the front card outwards, one step per frame. A new frame means Hyprland is keeping
    // up, so each request is answered at once and a window has almost no time to close in between.
    property int _captureRange: -3      // Skips the first two frames, which are slow to build
    readonly property var _quickWindow: keyScope.Window.window
    readonly property bool _holdCaptures: SwitcherService.holdCaptures
    on_HoldCapturesChanged: {
        if (_holdCaptures) _captureRange = -1;
        else if (_quickWindow) _quickWindow.update();
    }

    Connections {
        target: root._quickWindow
        enabled: !root._holdCaptures && root._captureRange < 3

        function onAfterAnimating() {
            root._captureRange++;
            root._quickWindow.update();
        }
    }

    // Full-screen transparent backdrop catches click-outside without HyprlandFocusGrab
    // conflicting with WlrKeyboardFocus.Exclusive
    color: "transparent"
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    WlrLayershell.namespace: Constants.glassNamespacePrefix + "switcher"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    // Inhibit compositor shortcuts while open so subsequent Tab / Shift+Tab / Alt release
    // route directly into QML with zero IPC latency
    ShortcutInhibitor {
        window: root
        enabled: SwitcherService.open
    }

    Item {
        id: keyScope
        anchors.fill: parent
        focus: true

        // Losing the keyboard mid-hold (session lock) means the Alt release will never reach us
        readonly property bool windowActive: Window.active
        property bool _hadKeyboard: false
        onWindowActiveChanged: {
            if (windowActive) _hadKeyboard = true;
            else if (_hadKeyboard) SwitcherService.cancel();
        }

        Keys.onPressed: (event) => {
            if (event.key === Qt.Key_Tab) {
                SwitcherService.next();
                event.accepted = true;
            } else if (event.key === Qt.Key_Backtab) {
                SwitcherService.prev();
                event.accepted = true;
            } else if (event.key === Qt.Key_Right || event.key === Qt.Key_L) {
                SwitcherService.next();
                event.accepted = true;
            } else if (event.key === Qt.Key_Left || event.key === Qt.Key_H) {
                SwitcherService.prev();
                event.accepted = true;
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                SwitcherService.commit();
                event.accepted = true;
            } else if (event.key === Qt.Key_Escape) {
                SwitcherService.cancel();
                event.accepted = true;
            } else if (event.key === Qt.Key_Delete || event.key === Qt.Key_X) {
                SwitcherService.closeAt(SwitcherService.selectedIndex);
                event.accepted = true;
            }
        }

        // Commit when Alt is released
        Keys.onReleased: (event) => {
            if (event.key === Qt.Key_Alt
                || event.key === Qt.Key_AltGr
                || event.key === Qt.Key_Meta) {
                SwitcherService.altReleased(true);
                event.accepted = true;
            }
        }

        // Clicking empty transparent space cancels cleanly; the wheel anywhere on screen steps through the carousel
        MouseArea {
            anchors.fill: parent
            onClicked: SwitcherService.cancel()
            onWheel: (wheel) => {
                // Qt turns the wheel sideways while Alt is held, which a WheelHandler would ignore
                const d = wheel.angleDelta;
                const n = wheelStepper.steps({ angleDelta: { y: Math.abs(d.y) >= Math.abs(d.x) ? d.y : d.x } });
                for (let i = 0; i < Math.abs(n); i++) SwitcherService.step(-n);
            }
            WheelStepper { id: wheelStepper }
        }

        // Centered floating depth carousel stage
        Item {
            id: stage
            width: root.stageWidth
            height: root.stageHeight
            anchors.centerIn: parent

            Repeater {
                // Keyed by window, so closing one keeps the other cards and their thumbnails
                model: ScriptModel {
                    values: SwitcherService.windows
                    objectProp: "normAddr"
                }

                delegate: SwitcherCard {
                    windowData: modelData
                    cardIndex: index
                    selectedIndex: SwitcherService.selectedIndex
                    totalCount: SwitcherService.count
                    cardWidth: root.cardWidth
                    cardHeight: root.cardHeight
                    cardTopY: root.cardTopY
                    shadowSpread: root.shadowSpread
                    panelEntered: root._entered
                    captureRange: root._captureRange
                    accentStart: root.activeAccentStart
                    accentEnd: root.activeAccentEnd

                    onCardClicked: (idx) => {
                        SwitcherService.selectIndex(idx);
                        SwitcherService.commit();
                    }
                    onCloseClicked: (idx) => {
                        SwitcherService.closeAt(idx);
                    }
                }
            }

            // Floating Liquid Glass Info Bar + Cycling Gradient Glow Line below the cards
            Item {
                id: infoBar
                readonly property var activeWin: SwitcherService.selectedWindow

                width: Math.min(root.stageWidth - 64, root.infoBarWidth)
                height: root.infoBarHeight
                x: Math.round((parent.width - width) * 0.5)
                y: root.cardTopY + root.cardHeight + root.infoBarGap
                z: 120

                opacity: root._entered ? 1.0 : 0.0
                scale: root._entered ? 1.0 : 0.96

                Behavior on opacity {
                    NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
                }
                Behavior on scale {
                    NumberAnimation { duration: 130; easing.type: Easing.OutCubic }
                }

                GlassSurface {
                    anchors.fill: parent
                    anchors.margins: -12
                    radius: Math.min(HostConfig.glassCornerRadius, 21)
                    shadowSpread: 12
                    bevelWidth: Math.min(HostConfig.glassBevelWidth, 14)
                    elevated: true
                    pointerGlowOverride: 0.0
                }

                // Seamless 2D horizontally gradiented glow + bottom rim line (single-pass GLSL, zero FBO)
                EdgeGlow {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    anchors.bottomMargin: 1
                    height: 26

                    colorStart: root.activeAccentStart
                    colorEnd: root.activeAccentEnd
                    glowStrength: Theme.isLight ? 0.26 : 0.34
                }

                // Borderless Adwaita Sans (tnum) layout: Workspace | Title | n/N
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    spacing: 12

                    // Left: icon + workspace number/name (borderless)
                    Row {
                        visible: Boolean(infoBar.activeWin && infoBar.activeWin.wsBadge.length > 0)
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 5

                        Icon {
                            icon: (infoBar.activeWin && infoBar.activeWin.isSpecial)
                                ? "auto_awesome"
                                : "workspaces"
                            size: 15
                            filled: true
                            animateColor: false
                            color: root.activeAccentStart
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            text: infoBar.activeWin ? infoBar.activeWin.wsBadge : ""
                            textFormat: Text.PlainText
                            color: Theme.textOnSurface
                            font.family: Constants.fontSans
                            font.pixelSize: Constants.fontSizeSm
                            font.weight: Font.DemiBold
                            font.features: ({ "tnum": 1 })
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    // Left hairline divider
                    Rectangle {
                        visible: Boolean(infoBar.activeWin && infoBar.activeWin.wsBadge.length > 0)
                        Layout.alignment: Qt.AlignVCenter
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 14
                        radius: 0.5
                        color: Theme.alpha(Theme.textOnSurface, Theme.isLight ? 0.14 : 0.16)
                    }

                    // Middle: centered window title
                    Text {
                        text: infoBar.activeWin ? infoBar.activeWin.title : ""
                        textFormat: Text.PlainText
                        color: Theme.textOnSurface
                        font.family: Constants.fontSans
                        font.pixelSize: Constants.fontSizeSm
                        font.weight: Font.Medium
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                    }

                    // Right hairline divider
                    Rectangle {
                        Layout.alignment: Qt.AlignVCenter
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 14
                        radius: 0.5
                        color: Theme.alpha(Theme.textOnSurface, Theme.isLight ? 0.14 : 0.16)
                    }

                    // Right: borderless n / N counter (Adwaita Sans tnum)
                    Row {
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 1

                        Text {
                            text: String(SwitcherService.selectedIndex + 1)
                            color: Theme.textOnSurface
                            font.family: Constants.fontSans
                            font.pixelSize: Constants.fontSizeSm
                            font.weight: Font.DemiBold
                            font.features: ({ "tnum": 1 })
                            anchors.baseline: denomTxt.baseline
                        }

                        Text {
                            id: denomTxt
                            text: "/" + Math.max(1, SwitcherService.count)
                            color: Theme.alpha(Theme.textOnSurfaceVariant, 0.58)
                            font.family: Constants.fontSans
                            font.pixelSize: Constants.fontSizeXs
                            font.weight: Font.Medium
                            font.features: ({ "tnum": 1 })
                        }
                    }
                }
            }
        }
    }
}
