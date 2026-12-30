import QtQuick
import QtQuick.Layouts
import "../../config"
import "../../components"
import "../../services"

Item {
    id: root

    property string mode: "apps"
    property int resultCount: 0
    property color accentColor: Theme.primary
    property bool captureHorizontalArrows: false

    signal queryEdited(string text)
    signal navigateVertical(int delta)
    signal navigateHorizontal(int delta)
    signal pageNavigate(int delta)
    signal activateRequested(bool shiftHeld)
    signal cycleModeRequested(int delta)
    signal resetModeRequested()
    signal clearRequested()
    signal deleteRequested()
    signal closeRequested()

    readonly property var meta: LauncherService.modeMeta(mode)

    implicitHeight: 48

    function focusInput(): void {
        queryInput.forceActiveFocus();
    }

    function setTextSilently(str: string): void {
        if (queryInput.text !== str) {
            queryInput.text = str;
            queryInput.cursorPosition = str.length;
        }
    }

    // Recessed translucent search well
    Rectangle {
        anchors.fill: parent
        radius: 15
        color: Theme.glassControlFill
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 12
        spacing: 10

        // Leading icon (reflects active mode + matugen section color)
        Icon {
            icon: root.meta.icon
            size: 20
            filled: root.mode !== "apps"
            color: root.mode !== "apps" ? root.accentColor : Theme.textOnSurfaceVariant
        }

        // Active mode pill badge when outside default Apps mode
        Rectangle {
            visible: root.mode !== "apps"
            implicitWidth: badgeRow.implicitWidth + 14
            implicitHeight: 24
            radius: 12
            color: Theme.alpha(root.accentColor, Theme.isLight ? 0.20 : 0.26)

            RowLayout {
                id: badgeRow
                anchors.centerIn: parent
                spacing: 4

                Text {
                    text: root.meta.label
                    color: root.accentColor
                    font.family: Constants.fontSans
                    font.pixelSize: Constants.fontSizeXs
                    font.weight: Font.DemiBold
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.resetModeRequested()
            }
        }

        // Main Spotlight input
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            Text {
                visible: queryInput.text.length === 0
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.right: parent.right
                text: root.meta.placeholder
                color: Theme.alpha(Theme.textOnSurfaceVariant, 0.62)
                font.family: Constants.fontSans
                font.pixelSize: Constants.fontSizeMd + 1
                font.weight: Font.Normal
                elide: Text.ElideRight
            }

            TextInput {
                id: queryInput
                anchors.fill: parent
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                focus: true
                selectByMouse: true
                color: Theme.textOnSurface
                selectionColor: Theme.alpha(Theme.primary, 0.35)
                selectedTextColor: Theme.textOnSurface
                font.family: Constants.fontSans
                font.pixelSize: Constants.fontSizeMd + 1
                font.weight: Font.Medium

                onTextEdited: root.queryEdited(text)

                Keys.onPressed: (event) => {
                    const ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
                    const shift = (event.modifiers & Qt.ShiftModifier) !== 0;

                    if (event.key === Qt.Key_Escape) {
                        root.closeRequested();
                        event.accepted = true;
                        return;
                    }
                    if (event.key === Qt.Key_Down || (ctrl && (event.key === Qt.Key_N || event.key === Qt.Key_J))) {
                        root.navigateVertical(1);
                        event.accepted = true;
                        return;
                    }
                    if (event.key === Qt.Key_Up || (ctrl && (event.key === Qt.Key_P || event.key === Qt.Key_K))) {
                        root.navigateVertical(-1);
                        event.accepted = true;
                        return;
                    }
                    if (event.key === Qt.Key_PageDown) {
                        root.pageNavigate(1);
                        event.accepted = true;
                        return;
                    }
                    if (event.key === Qt.Key_PageUp) {
                        root.pageNavigate(-1);
                        event.accepted = true;
                        return;
                    }
                    if (event.key === Qt.Key_Left) {
                        if (ctrl) {
                            root.cycleModeRequested(-1);
                            event.accepted = true;
                            return;
                        }
                        if (!shift && (root.captureHorizontalArrows || text.length === 0)) {
                            root.navigateHorizontal(-1);
                            event.accepted = true;
                            return;
                        }
                    }
                    if (event.key === Qt.Key_Right) {
                        if (ctrl) {
                            root.cycleModeRequested(1);
                            event.accepted = true;
                            return;
                        }
                        if (!shift && (root.captureHorizontalArrows || text.length === 0)) {
                            root.navigateHorizontal(1);
                            event.accepted = true;
                            return;
                        }
                    }
                    if (event.key === Qt.Key_Tab) {
                        root.cycleModeRequested(shift ? -1 : 1);
                        event.accepted = true;
                        return;
                    }
                    if (event.key === Qt.Key_Backtab) {
                        root.cycleModeRequested(-1);
                        event.accepted = true;
                        return;
                    }
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        root.activateRequested(shift);
                        event.accepted = true;
                        return;
                    }
                    if (event.key === Qt.Key_Backspace && text.length === 0 && root.mode !== "apps") {
                        root.resetModeRequested();
                        event.accepted = true;
                        return;
                    }
                    if (ctrl && event.key === Qt.Key_U) {
                        root.clearRequested();
                        event.accepted = true;
                        return;
                    }
                    if (event.key === Qt.Key_Delete && (ctrl || text.length === 0)) {
                        root.deleteRequested();
                        event.accepted = true;
                        return;
                    }
                }
            }
        }

        // Result count pill
        Text {
            visible: root.resultCount > 0
            text: String(root.resultCount)
            color: Theme.alpha(Theme.textOnSurfaceVariant, 0.70)
            font.family: Constants.fontMono
            font.pixelSize: Constants.fontSizeXs
            font.weight: Font.Medium
            font.features: ({ "tnum": 1 })
        }

        // Clear query button
        Item {
            visible: queryInput.text.length > 0
            implicitWidth: 24
            implicitHeight: 24

            Rectangle {
                anchors.fill: parent
                radius: 12
                color: clearMouse.containsMouse ? Theme.glassControlHover : Theme.glassWellFill
            }

            Icon {
                anchors.centerIn: parent
                icon: "close"
                size: 14
                color: Theme.textOnSurfaceVariant
            }

            MouseArea {
                id: clearMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.clearRequested();
                    queryInput.forceActiveFocus();
                }
            }
        }
    }
}
