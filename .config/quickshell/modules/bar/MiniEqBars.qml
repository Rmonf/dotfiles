import QtQuick
import "../../config"

Item {
    id: root

    property bool activePill: false
    property color activeColor: Theme.isLight ? Theme.textOnPrimary : Theme.textOnSurface

    implicitWidth: HostConfig.miniVizWidth
    implicitHeight: HostConfig.visualizerStyle === "wave" ? 18 : 14

    Behavior on implicitWidth {
        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
    }

    SpectrumCore {
        anchors.fill: parent
        contentWidth: HostConfig.miniVizWidth
        minBars: 3
        barsHeight: root.height
        maxBarHeight: 13
        waveWidth: root.width
        waveHeight: root.height
        idleOpacity: 0.45
        tinted: root.activePill
        tintColor: root.activeColor
    }
}
