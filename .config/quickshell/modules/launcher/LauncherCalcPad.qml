import QtQuick
import QtQuick.Layouts
import "../../config"
import "../../components"

Item {
    id: root

    property string expression: ""
    property string liveResult: ""
    property color accentColor: Theme.tertiary

    signal insertToken(string token)
    signal backspaceRequested()
    signal clearRequested()
    signal negateRequested()
    signal commitEqualsRequested()
    signal copyResultRequested(bool autoPaste)

    readonly property bool hasResult: liveResult.length > 0 && liveResult !== "Evaluating…"

    // High-contrast key ink helpers: keep vivid matugen hues in dark mode,
    // deepen toward textOnSurface in light mode so labels stay razor-sharp on sheer frost.
    readonly property color inkOp: Theme.isLight ? Theme.mixColor(Theme.primary, Theme.textOnSurface, 0.34) : Theme.primary
    readonly property color inkSci: Theme.isLight ? Theme.mixColor(Theme.tertiary, Theme.textOnSurface, 0.44) : Theme.tertiary
    readonly property color inkUtil: Theme.isLight ? Theme.mixColor(Theme.secondary, Theme.textOnSurface, 0.42) : Theme.secondary
    readonly property color inkDanger: Theme.isLight ? Theme.mixColor(Theme.error, Theme.textOnSurface, 0.28) : Theme.error
    readonly property color eqStopA: Theme.isLight ? Theme.mixColor(Theme.primary, "#000000", 0.10) : Theme.primary
    readonly property color eqStopB: Theme.isLight ? Theme.mixColor(Theme.tertiary, "#000000", 0.18) : Theme.tertiary

    // 7-column x 5-row scientific keypad:
    // Left 3 cols: scientific functions | Right 4 cols: numeric & primary operators
    readonly property var keys: [
        // Row 1
        { label: "sin",  token: "sin(",  kind: "sci" },
        { label: "cos",  token: "cos(",  kind: "sci" },
        { label: "tan",  token: "tan(",  kind: "sci" },
        { label: "(",    token: "(",     kind: "util" },
        { label: ")",    token: ")",     kind: "util" },
        { label: "%",    token: "%",     kind: "util" },
        { label: "C",    action: "clear", kind: "danger" },
        // Row 2
        { label: "ln",   token: "ln(",   kind: "sci" },
        { label: "log",  token: "log(",  kind: "sci" },
        { label: "√",    token: "sqrt(", kind: "sci" },
        { label: "7",    token: "7",     kind: "num" },
        { label: "8",    token: "8",     kind: "num" },
        { label: "9",    token: "9",     kind: "num" },
        { label: "÷",    token: "/",     kind: "op" },
        // Row 3
        { label: "x²",   token: "^2",    kind: "sci" },
        { label: "xʸ",   token: "^",     kind: "sci" },
        { label: "1/x",  token: "1/(",   kind: "sci" },
        { label: "4",    token: "4",     kind: "num" },
        { label: "5",    token: "5",     kind: "num" },
        { label: "6",    token: "6",     kind: "num" },
        { label: "×",    token: "*",     kind: "op" },
        // Row 4
        { label: "π",    token: "pi",    kind: "sci" },
        { label: "e",    token: "e",     kind: "sci" },
        { label: "x!",   token: "!",     kind: "sci" },
        { label: "1",    token: "1",     kind: "num" },
        { label: "2",    token: "2",     kind: "num" },
        { label: "3",    token: "3",     kind: "num" },
        { label: "−",    token: "-",     kind: "op" },
        // Row 5
        { label: "abs",  token: "abs(",  kind: "sci" },
        { label: "±",    action: "negate", kind: "sci" },
        { label: "⌫",    action: "back", kind: "util" },
        { label: "0",    token: "0",     kind: "num" },
        { label: ".",    token: ".",     kind: "num" },
        { label: "=",    action: "equals", kind: "eq" },
        { label: "+",    token: "+",     kind: "op" }
    ]

    function _triggerKey(k: var): void {
        if (k.action === "clear") root.clearRequested();
        else if (k.action === "back") root.backspaceRequested();
        else if (k.action === "negate") root.negateRequested();
        else if (k.action === "equals") root.commitEqualsRequested();
        else if (k.token) root.insertToken(k.token);
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 8

        // Live Result Readout Strip
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 54
            radius: 12
            color: Theme.glassControlFill

            Rectangle {
                visible: root.hasResult
                anchors.left: parent.left
                anchors.leftMargin: 5
                anchors.verticalCenter: parent.verticalCenter
                width: 3
                height: 30
                radius: 1.5
                gradient: Gradient {
                    orientation: Gradient.Vertical
                    GradientStop { position: 0.0; color: Theme.primary }
                    GradientStop { position: 1.0; color: Theme.tertiary }
                }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 10
                spacing: 10

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        visible: root.expression.trim().length > 0
                        Layout.fillWidth: true
                        text: root.expression
                        textFormat: Text.PlainText
                        color: Theme.alpha(Theme.textOnSurfaceVariant, 0.76)
                        font.family: Constants.fontMono
                        font.pixelSize: Constants.fontSizeXs - 1
                        elide: Text.ElideLeft
                    }

                    Text {
                        Layout.fillWidth: true
                        text: root.liveResult.length > 0 ? root.liveResult : "0"
                        textFormat: Text.PlainText
                        color: root.hasResult ? Theme.textOnSurface : Theme.alpha(Theme.textOnSurfaceVariant, 0.55)
                        font.family: Constants.fontMono
                        font.pixelSize: 22
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                        elide: Text.ElideRight
                    }
                }

                // Quick Copy & Paste buttons when a result is ready
                RowLayout {
                    visible: root.hasResult
                    spacing: 6

                    Item {
                        implicitWidth: copyRow.implicitWidth + 16
                        implicitHeight: 30

                        Rectangle {
                            anchors.fill: parent
                            radius: 9
                            color: copyMouse.containsMouse
                                ? Theme.alpha(root.accentColor, Theme.isLight ? 0.30 : 0.36)
                                : Theme.alpha(root.accentColor, Theme.isLight ? 0.20 : 0.24)
                        }

                        RowLayout {
                            id: copyRow
                            anchors.centerIn: parent
                            spacing: 4

                            Icon {
                                icon: "content_copy"
                                size: 13
                                color: root.accentColor
                            }
                            Text {
                                text: "Copy"
                                color: root.accentColor
                                font.family: Constants.fontSans
                                font.pixelSize: Constants.fontSizeXs
                                font.weight: Font.DemiBold
                            }
                        }

                        MouseArea {
                            id: copyMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.copyResultRequested(false)
                        }
                    }

                    Item {
                        implicitWidth: 30
                        implicitHeight: 30

                        Rectangle {
                            anchors.fill: parent
                            radius: 9
                            color: pasteMouse.containsMouse ? Theme.glassControlHover : Theme.glassWellFill
                        }

                        Icon {
                            anchors.centerIn: parent
                            icon: "content_paste_go"
                            size: 15
                            color: Theme.textOnSurfaceVariant
                        }

                        MouseArea {
                            id: pasteMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.copyResultRequested(true)
                        }
                    }
                }
            }
        }

        // 7x5 Scientific Keypad Grid
        GridLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: 7
            columnSpacing: 6
            rowSpacing: 6

            Repeater {
                model: root.keys

                delegate: Item {
                    id: btn
                    required property var modelData
                    readonly property string k: modelData.kind || "num"

                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    scale: keyMouse.pressed ? 0.94 : 1.0
                    Behavior on scale {
                        NumberAnimation { duration: 75; easing.type: Easing.OutCubic }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: 10
                        visible: btn.k === "eq"
                        opacity: keyMouse.containsMouse ? 1.0 : (Theme.isLight ? 0.94 : 0.88)
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: root.eqStopA }
                            GradientStop { position: 1.0; color: root.eqStopB }
                        }

                        Behavior on opacity {
                            NumberAnimation { duration: 85 }
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: 10
                        visible: btn.k !== "eq"
                        color: {
                            if (btn.k === "op") {
                                return keyMouse.containsMouse
                                    ? Theme.alpha(Theme.primary, Theme.isLight ? 0.34 : 0.36)
                                    : Theme.alpha(Theme.primary, Theme.isLight ? 0.22 : 0.23);
                            }
                            if (btn.k === "sci") {
                                return keyMouse.containsMouse
                                    ? Theme.alpha(Theme.tertiary, Theme.isLight ? 0.32 : 0.30)
                                    : Theme.alpha(Theme.tertiary, Theme.isLight ? 0.20 : 0.15);
                            }
                            if (btn.k === "util") {
                                return keyMouse.containsMouse
                                    ? Theme.alpha(Theme.secondary, Theme.isLight ? 0.34 : 0.32)
                                    : Theme.alpha(Theme.secondary, Theme.isLight ? 0.22 : 0.18);
                            }
                            if (btn.k === "danger") {
                                return keyMouse.containsMouse
                                    ? Theme.alpha(Theme.error, Theme.isLight ? 0.34 : 0.36)
                                    : Theme.alpha(Theme.error, Theme.isLight ? 0.22 : 0.22);
                            }
                            return keyMouse.containsMouse ? Theme.glassControlHover : Theme.glassControlFill;
                        }

                        Behavior on color {
                            ColorAnimation { duration: 85 }
                        }
                    }

                    Text {
                        anchors.centerIn: parent
                        text: btn.modelData.label
                        color: {
                            if (btn.k === "eq") return Theme.isLight ? "#ffffff" : Theme.textOnPrimary;
                            if (btn.k === "op") return root.inkOp;
                            if (btn.k === "sci") return root.inkSci;
                            if (btn.k === "util") return root.inkUtil;
                            if (btn.k === "danger") return root.inkDanger;
                            return Theme.textOnSurface;
                        }
                        font.family: (btn.k === "num" || btn.k === "op" || btn.k === "eq") ? Constants.fontMono : Constants.fontSans
                        font.pixelSize: (btn.k === "num" || btn.k === "op" || btn.k === "eq")
                            ? (Constants.fontSizeMd + 1)
                            : Constants.fontSizeXs + 1
                        font.weight: (btn.k === "num" || btn.k === "op" || btn.k === "eq" || btn.k === "danger" || Theme.isLight)
                            ? Font.DemiBold
                            : Font.Medium
                    }

                    MouseArea {
                        id: keyMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root._triggerKey(btn.modelData)
                    }
                }
            }
        }
    }
}
