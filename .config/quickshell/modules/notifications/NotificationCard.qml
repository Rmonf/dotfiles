import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import "../../config"
import "../../components"
import "../../services"

Item {
    id: root

    // "toast": floating Liquid Glass overlay card | "history": borderless well inside Home / Popover
    property string variant: "toast"
    property bool compact: false
    property int cardWidth: 320
    property real shadowSpread: variant === "toast" ? 10 : 0

    property string uid: ""
    property string appName: ""
    property string summary: ""
    property string body: ""
    property string iconSource: ""
    property string imageSource: ""
    property string urgency: "normal"            // "low" | "normal" | "critical"
    property real timestampMs: 0
    property real nowMs: 0
    property real timerProgress: -1.0
    property bool hasActions: false
    property bool hasInlineReply: false
    property string inlineReplyPlaceholder: "Reply…"
    property bool closing: false
    property int rev: 0

    signal bodyClicked(string uid)
    signal dismissClicked(string uid)
    signal actionClicked(string uid, string actionId)
    signal replySubmitted(string uid, string text)
    // Keyboard need of the reply field: 0 none | 1 being typed in | 2 just clicked, window not focused yet
    readonly property int replyKeyboard: replyLoader.item ? replyLoader.item.keyboard : 0

    readonly property bool isToast: variant === "toast"
    readonly property bool isCritical: urgency === "critical"
    readonly property bool isLow: urgency === "low"
    readonly property int padH: compact ? 10 : 12
    readonly property int padV: compact ? 9 : 11
    readonly property int iconSize: compact ? 30 : 36

    readonly property var actions: {
        void rev;
        return hasActions ? NotificationStore.actionsFor(uid) : [];
    }

    // Embedded images die with their notification, so a rebuilt history card falls back to the app icon
    property string _failedImage: ""
    readonly property bool usesImage: imageSource.length > 0 && imageSource !== _failedImage
    readonly property string effectiveMediaSrc: usesImage ? imageSource : iconSource
    readonly property string timeLabel: NotificationStore.formatRelativeTime(timestampMs, nowMs)

    property bool _entered: !isToast
    Component.onCompleted: {
        if (isToast) {
            Qt.callLater(() => { _entered = true; });
        }
    }

    implicitWidth: cardWidth
    implicitHeight: contentCol.implicitHeight + padV * 2
    width: cardWidth
    height: implicitHeight

    opacity: closing ? 0.0 : (isToast ? (_entered ? 1.0 : 0.0) : 1.0)

    Behavior on opacity {
        NumberAnimation { duration: root.closing ? 115 : 145; easing.type: Easing.OutCubic }
    }

    transform: Translate {
        x: (root.closing || (root.isToast && !root._entered)) ? 34 : 0
        Behavior on x {
            NumberAnimation { duration: root.closing ? 115 : 145; easing.type: Easing.OutCubic }
        }
    }

    // Non-stealing hover tracker: pauses toast auto-expire while pointer is anywhere over the card
    HoverHandler {
        id: cardHover
        onHoveredChanged: {
            if (root.isToast && root.uid.length > 0) {
                NotificationStore.setToastHovered(root.uid, hovered || (replyLoader.item !== null && replyLoader.item.fieldFocused));
            }
        }
    }

    // Floating Liquid Glass backing (extends outward by shadowSpread so layout height == exact visible height)
    Loader {
        anchors.fill: parent
        anchors.margins: -root.shadowSpread
        active: root.isToast
        sourceComponent: Component {
            GlassSurface {
                radius: Math.min(HostConfig.glassCornerRadius, Constants.radiusLg)
                shadowSpread: root.shadowSpread
                bevelWidth: Math.min(HostConfig.glassBevelWidth, 14)
                elevated: true
                hovered: cardHover.hovered
                // Disable per-pixel pointer tracking so GlassSurface caches via layer.enabled
                pointerGlowOverride: 0.0
            }
        }
    }

    // Borderless inner well backing (history mode)
    Rectangle {
        anchors.fill: parent
        visible: !root.isToast
        radius: root.compact ? Constants.radiusMd : 16
        color: cardHover.hovered ? Theme.glassWellHover : Theme.glassWellFill

        Behavior on color {
            ColorAnimation { duration: Constants.animFast }
        }
    }

    // Subtle left vertical accent bar for Critical notifications (no full border)
    Rectangle {
        visible: root.isCritical
        x: 4
        y: 10
        width: 3
        height: Math.max(18, root.height - 20)
        radius: 1.5

        gradient: Gradient {
            orientation: Gradient.Vertical
            GradientStop { position: 0.0; color: Theme.error }
            GradientStop { position: 1.0; color: "#ff4d6d" }
        }
    }

    // Card body click in toast mode (underneath action buttons / reply input): left activates, right/middle dismiss
    MouseArea {
        anchors.fill: parent
        enabled: root.isToast
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onClicked: (mouse) => {
            if (mouse.button === Qt.LeftButton) root.bodyClicked(root.uid);
            else root.dismissClicked(root.uid);
        }
    }

    // Seamless 2D gradient countdown bar along the bottom edge (<=30 Hz, pauses on hover)
    Loader {
        active: root.isToast && root.timerProgress > 0.005
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.leftMargin: 14
        anchors.bottomMargin: 1
        width: Math.max(0, (parent.width - 28) * Math.max(0.0, Math.min(1.0, root.timerProgress)))
        height: 16

        sourceComponent: Component {
            EdgeGlow {
                colorStart: root.isCritical
                    ? Theme.error
                    : (root.isLow ? Theme.textOnSurfaceVariant : Theme.primary)
                colorEnd: root.isCritical
                    ? "#ff4d6d"
                    : (root.isLow
                        ? Theme.mixColor(Theme.textOnSurfaceVariant, Theme.secondary, 0.55)
                        : Theme.mixColor(Theme.primary, Theme.tertiary, 0.55))
                glowStrength: Theme.isLight ? 0.20 : 0.28
            }
        }
    }

    ColumnLayout {
        id: contentCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: root.padH + (root.isCritical ? 5 : 0)
        anchors.rightMargin: root.padH
        anchors.topMargin: root.padV
        spacing: root.compact ? 6 : 8

        RowLayout {
            Layout.fillWidth: true
            spacing: root.compact ? 9 : 11

            // App icon / notification image thumbnail (strictly capped sourceSize, cache: false)
            Item {
                Layout.preferredWidth: root.iconSize
                Layout.preferredHeight: root.iconSize
                Layout.alignment: Qt.AlignTop

                ClippingRectangle {
                    anchors.fill: parent
                    radius: root.compact ? 8 : 10
                    color: Theme.glassControlFill
                    visible: root.effectiveMediaSrc.length > 0 && thumbImg.status === Image.Ready

                    Image {
                        id: thumbImg
                        anchors.fill: parent
                        source: root.effectiveMediaSrc
                        onStatusChanged: if (status === Image.Error && root.usesImage) root._failedImage = root.imageSource
                        fillMode: root.usesImage ? Image.PreserveAspectCrop : Image.PreserveAspectFit
                        asynchronous: true
                        cache: false
                        sourceSize: Qt.size(root.iconSize * 2, root.iconSize * 2)
                    }
                }

                // Fallback Material Symbol squircle badge
                Rectangle {
                    anchors.fill: parent
                    radius: root.compact ? 9 : 11
                    visible: !(root.effectiveMediaSrc.length > 0 && thumbImg.status === Image.Ready)
                    color: root.isCritical
                        ? Theme.alpha(Theme.error, Theme.isLight ? 0.20 : 0.26)
                        : (root.isLow
                            ? Theme.glassControlFill
                            : Theme.alpha(Theme.primary, Theme.isLight ? 0.18 : 0.22))

                    Icon {
                        anchors.centerIn: parent
                        icon: root.isCritical ? "priority_high" : "notifications"
                        size: root.compact ? 17 : 20
                        filled: true
                        color: root.isCritical
                            ? Theme.error
                            : (root.isLow ? Theme.textOnSurfaceVariant : Theme.primary)
                    }
                }
            }

            // Text stack: App/Time/Dismiss header + Summary + Body
            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 2

                // Top meta row
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        text: root.appName.length > 0 ? root.appName : "Notification"
                        textFormat: Text.PlainText
                        color: Theme.textOnSurfaceVariant
                        font.family: Constants.fontSans
                        font.pixelSize: Constants.fontSizeXs
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                        Layout.maximumWidth: 130
                    }

                    Text {
                        text: "·  " + root.timeLabel
                        color: Theme.alpha(Theme.textOnSurfaceVariant, 0.72)
                        font.family: Constants.fontSans
                        font.pixelSize: Constants.fontSizeXs
                    }

                    // Critical pill tag
                    Rectangle {
                        visible: root.isCritical
                        implicitWidth: critText.implicitWidth + 10
                        implicitHeight: 17
                        radius: 8.5
                        color: Theme.alpha(Theme.error, Theme.isLight ? 0.18 : 0.26)

                        Text {
                            id: critText
                            anchors.centerIn: parent
                            text: "Critical"
                            color: Theme.error
                            font.family: Constants.fontSans
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }
                    }

                    Item { Layout.fillWidth: true }

                    // Dismiss / close button
                    Item {
                        Layout.preferredWidth: 22
                        Layout.preferredHeight: 22

                        Rectangle {
                            anchors.fill: parent
                            radius: 11
                            color: closeMouse.containsMouse
                                ? Theme.glassControlHover
                                : (cardHover.hovered ? Theme.glassControlFill : "transparent")

                            Behavior on color {
                                ColorAnimation { duration: 110 }
                            }
                        }

                        Icon {
                            anchors.centerIn: parent
                            icon: "close"
                            size: 14
                            color: closeMouse.containsMouse
                                ? Theme.textOnSurface
                                : Theme.textOnSurfaceVariant
                        }

                        MouseArea {
                            id: closeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.dismissClicked(root.uid)
                        }
                    }
                }

                // Summary
                Text {
                    visible: root.summary.length > 0
                    text: root.summary
                    textFormat: Text.PlainText
                    color: Theme.textOnSurface
                    font.family: Constants.fontSans
                    font.pixelSize: Constants.fontSizeSm
                    font.weight: Font.DemiBold
                    wrapMode: Text.Wrap
                    maximumLineCount: root.compact ? 1 : 2
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }

                // Body
                Text {
                    visible: root.body.length > 0
                    text: root.body
                    textFormat: Text.PlainText
                    color: Theme.textOnSurfaceVariant
                    font.family: Constants.fontSans
                    font.pixelSize: Constants.fontSizeXs
                    wrapMode: Text.Wrap
                    maximumLineCount: root.compact ? 2 : (root.isToast ? 3 : 4)
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }
        }

        // Action buttons row (if any)
        Flow {
            visible: root.actions.length > 0 && !root.compact
            Layout.fillWidth: true
            spacing: 6

            Repeater {
                model: root.actions

                delegate: Item {
                    id: actionPill
                    readonly property bool isHovered: actionMouse.containsMouse

                    implicitWidth: Math.min(contentCol.width, actionLabel.implicitWidth + 22)
                    implicitHeight: 26

                    scale: actionMouse.pressed ? 0.96 : 1.0
                    Behavior on scale {
                        NumberAnimation { duration: 90; easing.type: Easing.OutCubic }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: 13
                        color: actionPill.isHovered
                            ? Theme.alpha(root.isCritical ? Theme.error : Theme.primary, Theme.isLight ? 0.22 : 0.28)
                            : Theme.glassControlFill

                        Behavior on color {
                            ColorAnimation { duration: 120 }
                        }
                    }

                    Text {
                        id: actionLabel
                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, actionPill.implicitWidth - 16)
                        text: modelData.text
                        textFormat: Text.PlainText
                        color: actionPill.isHovered
                            ? (root.isCritical ? Theme.error : Theme.primary)
                            : Theme.textOnSurface
                        font.family: Constants.fontSans
                        font.pixelSize: Constants.fontSizeXs
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                        horizontalAlignment: Text.AlignHCenter
                    }

                    MouseArea {
                        id: actionMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.actionClicked(root.uid, modelData.identifier)
                    }
                }
            }
        }

        // Optional inline reply input bar: built on first use, then only hidden, so that an update which
        // drops the reply option and one which brings it back do not lose the typed text
        Loader {
            id: replyLoader
            readonly property bool wanted: root.hasInlineReply && !root.compact
            onWantedChanged: if (wanted) active = true

            active: false
            visible: wanted
            Layout.fillWidth: true

            sourceComponent: Component {
                RowLayout {
                    id: replyRow
                    spacing: 6

                    readonly property bool fieldFocused: replyInput.activeFocus
                    readonly property int keyboard: replyGrabTimer.running ? 2 : (fieldFocused ? 1 : 0)

                    // The Loader is a focus scope of its own: without its focus cleared too, it would keep the keys
                    function releaseFocus(): void {
                        replyInput.focus = false;
                        replyLoader.focus = false;
                    }

                    function submit(): void {
                        const payload = replyInput.text.trim();
                        if (payload.length === 0) return;
                        replyInput.text = "";
                        releaseFocus();
                        root.replySubmitted(root.uid, payload);
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 30
                        radius: 10
                        color: replyInput.activeFocus
                            ? Theme.glassControlHover
                            : Theme.glassControlFill

                        Behavior on color {
                            ColorAnimation { duration: 120 }
                        }

                        // The field's side padding must not count as a click on the toast body
                        MouseArea {
                            anchors.fill: parent
                            enabled: root.isToast
                        }

                        // Upper bound for the focus request, in case the compositor never grants it
                        Timer {
                            id: replyGrabTimer
                            interval: 400
                        }

                        TextInput {
                            id: replyInput
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            verticalAlignment: TextInput.AlignVCenter
                            color: Theme.textOnSurface
                            selectionColor: Theme.alpha(Theme.primary, 0.35)
                            selectedTextColor: Theme.textOnSurface
                            font.family: Constants.fontSans
                            font.pixelSize: Constants.fontSizeXs
                            clip: true

                            onActiveFocusChanged: {
                                if (root.isToast && root.uid.length > 0) {
                                    NotificationStore.setToastHovered(root.uid, cardHover.hovered || activeFocus);
                                }
                            }

                            // activeFocus says nothing about the window itself having the keyboard
                            readonly property bool windowActive: Window.active
                            onWindowActiveChanged: if (windowActive) replyGrabTimer.stop()

                            TapHandler {
                                onPressedChanged: {
                                    if (pressed && root.isToast && !replyInput.windowActive) replyGrabTimer.restart();
                                }
                            }

                            Keys.onReturnPressed: replyRow.submit()
                            Keys.onEscapePressed: replyRow.releaseFocus()

                            Text {
                                anchors.fill: parent
                                verticalAlignment: Text.AlignVCenter
                                text: root.inlineReplyPlaceholder
                                textFormat: Text.PlainText
                                color: Theme.alpha(Theme.textOnSurfaceVariant, 0.65)
                                font: replyInput.font
                                visible: replyInput.text.length === 0
                                elide: Text.ElideRight
                            }
                        }
                    }

                    Item {
                        Layout.preferredWidth: 30
                        Layout.preferredHeight: 30

                        readonly property bool canSend: replyInput.text.trim().length > 0

                        Rectangle {
                            anchors.fill: parent
                            radius: 10
                            color: parent.canSend
                                ? Theme.alpha(Theme.primary, sendMouse.containsMouse ? 0.34 : 0.24)
                                : Theme.glassControlFill

                            Behavior on color {
                                ColorAnimation { duration: 120 }
                            }
                        }

                        Icon {
                            anchors.centerIn: parent
                            icon: "send"
                            size: 15
                            filled: true
                            color: parent.canSend ? Theme.primary : Theme.textOnSurfaceVariant
                        }

                        MouseArea {
                            id: sendMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: parent.canSend ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: replyRow.submit()
                        }
                    }
                }
            }
        }
    }
}
