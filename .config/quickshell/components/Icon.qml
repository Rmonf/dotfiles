import QtQuick
import "../config"

Text {
    id: root

    property string icon: ""
    property int size: 18
    property bool filled: false
    property int weight: 400 // Only used by the variable fallback font, not the static icon fonts
    property bool animateColor: true

    text: root.icon
    color: Theme.textOnSurface
    font.family: root.filled ? Constants.fontIconsFilled : Constants.fontIcons
    font.pixelSize: root.size
    font.hintingPreference: Font.PreferNoHinting
    font.variableAxes: Constants.usingStaticIcons ? ({}) : ({
        "FILL": root.filled ? 1 : 0,
        "wght": root.weight,
        "GRAD": 0,
        "opsz": Math.max(24, Math.min(48, root.size))
    })

    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
    renderType: Text.NativeRendering

    Behavior on color {
        enabled: root.animateColor
        ColorAnimation { duration: Constants.animFast }
    }
}
